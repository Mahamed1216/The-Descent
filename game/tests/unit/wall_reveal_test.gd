extends GdUnitTestSuite
## The screen may show the wall a sight line ends on, and nothing else it could
## not already show.
##
## The darkness rule is non negotiable, so the one property that makes revealing
## walls acceptable is checked by brute force rather than argued: every point the
## display polygon adds to the line of sight polygon must lie inside a solid.

const VIEW: float = 380.0
const CELL: Vector2i = Vector2i(384, 288)
const WALL: int = 32
const DOOR: int = 64

## Samples this close to a solid's edge count as inside it. The polygons are
## floating point and a sample sitting on a wall's surface can land either side.
const EDGE_SLACK: float = 1.0

## Both rooms and a margin of void around them.
const ROOMS_AREA: Rect2 = Rect2(-40, -40, CELL.x * 2 + 80, CELL.y + 80)


func _display(origin: Vector2, solids: Array[Rect2]) -> PackedVector2Array:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(
		origin, WallGeometry.segments_for(solids), VIEW
	)
	return WallReveal.extend(origin, polygon, solids)


func _sight(origin: Vector2, solids: Array[Rect2]) -> PackedVector2Array:
	return VisibilityPolygon.compute(origin, WallGeometry.segments_for(solids), VIEW)


## Two rooms side by side at the art pass scale, joined by a doorway, with a
## pillar in the first.
func _two_rooms(door_shut: bool) -> Array[Rect2]:
	var solids: Array[Rect2] = []
	for wall in RoomGeometry.perimeter_walls(RoomSide.Side.EAST, CELL, WALL, DOOR):
		solids.append(wall)
	for wall in RoomGeometry.perimeter_walls(RoomSide.Side.WEST, CELL, WALL, DOOR):
		solids.append(Rect2(wall.position + Vector2(CELL.x, 0), wall.size))
	solids.append(Rect2(128, 112, 32, 32))

	if door_shut:
		var panel: Rect2 = RoomGeometry.door_panel(RoomSide.Side.EAST, WALL, DOOR)
		var centre: Vector2 = RoomGeometry.door_offset(RoomSide.Side.EAST, CELL)
		for half in RoomGeometry.door_halves(panel, RoomSide.Side.EAST):
			solids.append(Rect2(centre + half.position, half.size))
	return solids


func _inside_any(point: Vector2, solids: Array[Rect2]) -> bool:
	for rect in solids:
		if rect.grow(EDGE_SLACK).has_point(point):
			return true
	return false


## Every sample the display polygon admits that line of sight does not, as a list
## of failures, so a regression names where it leaked.
##
## Both polygons are tested wedge by wedge around the viewer, which is exactly how
## the shadow overlay paints them, so this checks what reaches the screen.
func _leaks(origin: Vector2, solids: Array[Rect2], area: Rect2) -> Array[Vector2]:
	var sight: PackedVector2Array = _sight(origin, solids)
	var display: PackedVector2Array = WallReveal.extend(origin, sight, solids)
	var sight_angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(origin, sight)
	var display_angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(origin, display)

	var leaks: Array[Vector2] = []
	for y in range(int(area.position.y), int(area.end.y), 2):
		for x in range(int(area.position.x), int(area.end.x), 2):
			var point: Vector2 = Vector2(x, y) + Vector2(0.5, 0.5)
			if not VisibilityPolygon.contains_in_sweep(origin, display, display_angles, point):
				continue
			if VisibilityPolygon.contains_in_sweep(origin, sight, sight_angles, point):
				continue
			if not _inside_any(point, solids):
				leaks.append(point)
	return leaks


# --- The wall itself is shown -----------------------------------------------


func test_a_wall_in_sight_is_shown_through_its_depth() -> void:
	var wall: Array[Rect2] = [Rect2(50, -100, 32, 200)]
	var sight: PackedVector2Array = _sight(Vector2.ZERO, wall)
	var display: PackedVector2Array = _display(Vector2.ZERO, wall)

	var inside_wall: Vector2 = Vector2(66, 0)
	assert_bool(VisibilityPolygon.contains(sight, inside_wall)).is_false()
	assert_bool(VisibilityPolygon.contains(display, inside_wall)).is_true()
	assert_bool(VisibilityPolygon.contains(display, Vector2(80, 0))).is_true()


func test_nothing_behind_the_wall_is_shown() -> void:
	var wall: Array[Rect2] = [Rect2(50, -100, 32, 200)]
	var display: PackedVector2Array = _display(Vector2.ZERO, wall)

	assert_bool(VisibilityPolygon.contains(display, Vector2(84, 0))).is_false()
	assert_bool(VisibilityPolygon.contains(display, Vector2(150, 40))).is_false()


func test_a_second_wall_directly_behind_the_first_stays_hidden() -> void:
	# Two rooms' walls back to back, as every shared cell edge is built.
	var walls: Array[Rect2] = [Rect2(50, -100, 32, 200), Rect2(82, -100, 32, 200)]
	var display: PackedVector2Array = _display(Vector2.ZERO, walls)

	assert_bool(VisibilityPolygon.contains(display, Vector2(70, 0))).is_true()
	assert_bool(VisibilityPolygon.contains(display, Vector2(90, 0))).is_false()


func test_a_shut_door_shows_only_the_half_facing_the_viewer() -> void:
	var solids: Array[Rect2] = _two_rooms(true)
	var viewer: Vector2 = Vector2(260, 144)
	var display: PackedVector2Array = _display(viewer, solids)

	assert_bool(VisibilityPolygon.contains(display, Vector2(CELL.x - 8, 144))).is_true()
	assert_bool(VisibilityPolygon.contains(display, Vector2(CELL.x + 8, 144))).is_false()


func test_no_solids_leaves_the_polygon_unchanged() -> void:
	var sight: PackedVector2Array = _sight(Vector2.ZERO, [Rect2(50, -100, 32, 200)])
	var none: Array[Rect2] = []
	assert_that(WallReveal.extend(Vector2.ZERO, sight, none)).is_equal(sight)


# --- Nothing but solid is ever added ----------------------------------------


func test_revealed_ground_is_always_inside_a_solid() -> void:
	var viewers: Array[Vector2] = [
		Vector2(256, 176),
		Vector2(60, 60),
		Vector2(300, 250),
		Vector2(150, 200),
		Vector2(CELL.x, 144),
		Vector2(CELL.x + 200, 100),
	]
	for shut in [false, true]:
		var solids: Array[Rect2] = _two_rooms(shut)
		for viewer in viewers:
			var leaks: Array[Vector2] = _leaks(viewer, solids, ROOMS_AREA)
			(
				assert_array(leaks)
				. override_failure_message(
					(
						"door shut %s, viewer %s revealed open ground at %s"
						% [shut, viewer, leaks.slice(0, 5)]
					)
				)
				. is_empty()
			)


func test_a_wall_crossing_the_view_limit_adds_no_open_ground() -> void:
	# The case that rules out pushing each vertex out on its own: a long wall runs
	# out past view distance, so one sight line ends on it and the next ends in
	# open ground short of it.
	var solids: Array[Rect2] = [Rect2(-600, 300, 1200, 32)]
	var leaks: Array[Vector2] = _leaks(Vector2.ZERO, solids, Rect2(-400, 200, 800, 140))
	assert_array(leaks).override_failure_message("leaked at %s" % [leaks.slice(0, 5)]).is_empty()


func test_the_result_stays_sorted_around_the_viewer() -> void:
	# The shadow overlay builds its wedges on this. A vertex out of angular order
	# would fold a wedge back over ground that should be dark.
	var viewer: Vector2 = Vector2(256, 176)
	var display: PackedVector2Array = _display(viewer, _two_rooms(true))

	var angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(viewer, display)
	for index in range(1, angles.size()):
		# Allowing for the rounding of two points on one ray, which is no disorder.
		assert_float(angles[index]).is_greater_equal(angles[index - 1] - 0.000001)
	# Once round and no further.
	assert_float(angles[angles.size() - 1] - angles[0]).is_less_equal(TAU + 0.01)


# --- ray_span ---------------------------------------------------------------


func test_ray_span_reports_entry_and_exit() -> void:
	var span: Vector2 = WallReveal.ray_span(Vector2.ZERO, Vector2.RIGHT, Rect2(10, -5, 20, 10))
	assert_float(span.x).is_equal_approx(10.0, 0.001)
	assert_float(span.y).is_equal_approx(30.0, 0.001)


func test_ray_span_misses_a_rectangle_off_the_line() -> void:
	var span: Vector2 = WallReveal.ray_span(Vector2.ZERO, Vector2.RIGHT, Rect2(10, 5, 20, 10))
	assert_that(span).is_equal(WallReveal.NO_SPAN)


func test_ray_span_ignores_a_rectangle_behind_the_origin() -> void:
	var span: Vector2 = WallReveal.ray_span(Vector2.ZERO, Vector2.RIGHT, Rect2(-30, -5, 20, 10))
	assert_that(span).is_equal(WallReveal.NO_SPAN)
