extends GdUnitTestSuite
## Guards the visibility polygon, the single source of truth that both masks the
## screen and decides what the game will admit to.

## A room at the art pass scale.
const ROOM: Vector2i = Vector2i(384, 288)


func _pillar() -> PackedVector2Array:
	return Occlusion.rect_to_segments(Rect2(30.0, -10.0, 20.0, 20.0))


func test_open_ground_produces_a_ring_at_the_view_distance() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(
		Vector2.ZERO, PackedVector2Array(), 100.0
	)
	assert_int(polygon.size()).is_greater(8)
	for point in polygon:
		assert_float(point.length()).is_equal_approx(100.0, 0.5)


func test_the_viewer_is_always_inside_its_own_polygon() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 200.0)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2.ZERO)).is_true()


func test_a_pillar_casts_a_shadow_behind_itself() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 200.0)
	# In front of the pillar is visible.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(20.0, 0.0))).is_true()
	# Directly behind it is not.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 0.0))).is_false()
	# Beside it, clear of the shadow, is visible again.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 90.0))).is_true()


func test_polygon_is_clipped_to_the_view_distance() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(
		Vector2.ZERO, PackedVector2Array(), 80.0
	)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(70.0, 0.0))).is_true()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(200.0, 0.0))).is_false()


func test_a_doorway_lets_sight_through_but_not_around() -> void:
	# A wall at x = 40 with a gap between y = -6 and y = 6.
	var wall: PackedVector2Array = PackedVector2Array(
		[
			Vector2(40.0, -100.0),
			Vector2(40.0, -6.0),
			Vector2(40.0, 6.0),
			Vector2(40.0, 100.0),
		]
	)
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, wall, 200.0)

	# Straight through the gap is visible.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 0.0))).is_true()
	# Off to the side, behind the solid wall, is not.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(120.0, 70.0))).is_false()


func test_stepping_sideways_changes_what_the_doorway_reveals() -> void:
	# This is the behaviour that makes a corridor open up as the player moves,
	# and it is why rays are nudged either side of each corner.
	var wall: PackedVector2Array = PackedVector2Array(
		[
			Vector2(40.0, -100.0),
			Vector2(40.0, -6.0),
			Vector2(40.0, 6.0),
			Vector2(40.0, 100.0),
		]
	)
	var target: Vector2 = Vector2(120.0, 40.0)

	# A sightline from (0, y) to the target crosses the wall at (2y + 40) / 3.
	# From the centre that is 13.3, inside the solid lower wall, so the target
	# is hidden.
	var centred: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, wall, 250.0)
	assert_bool(VisibilityPolygon.contains(centred, target)).is_false()

	# From y = -20 the same sightline crosses at 0, squarely inside the gap, so
	# stepping up the corridor brings the target into view.
	var offset: PackedVector2Array = VisibilityPolygon.compute(Vector2(0.0, -20.0), wall, 250.0)
	assert_bool(VisibilityPolygon.contains(offset, target)).is_true()


func test_a_sealed_box_confines_the_viewer() -> void:
	var box: PackedVector2Array = Occlusion.rect_to_segments(Rect2(-40.0, -40.0, 80.0, 80.0))
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, box, 300.0)

	assert_bool(VisibilityPolygon.contains(polygon, Vector2(20.0, 20.0))).is_true()
	# Nothing outside the box may be seen, in any direction.
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(100.0, 0.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(-100.0, 0.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(0.0, 100.0))).is_false()
	assert_bool(VisibilityPolygon.contains(polygon, Vector2(0.0, -100.0))).is_false()


func test_zero_view_distance_produces_no_polygon() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 0.0)
	assert_int(polygon.size()).is_equal(0)
	assert_bool(VisibilityPolygon.contains(polygon, Vector2.ZERO)).is_false()


func test_contains_rejects_a_degenerate_polygon() -> void:
	(
		assert_bool(VisibilityPolygon.contains(PackedVector2Array([Vector2.ZERO]), Vector2.ZERO))
		. is_false()
	)


func test_polygon_is_deterministic() -> void:
	var first: PackedVector2Array = VisibilityPolygon.compute(Vector2(5.0, 7.0), _pillar(), 150.0)
	var second: PackedVector2Array = VisibilityPolygon.compute(Vector2(5.0, 7.0), _pillar(), 150.0)
	assert_int(first.size()).is_equal(second.size())
	for index in first.size():
		assert_vector(first[index]).is_equal(second[index])


func test_circle_helper_produces_the_requested_radius() -> void:
	var circle: PackedVector2Array = VisibilityPolygon.circle(Vector2(10.0, 10.0), 25.0, 16)
	assert_int(circle.size()).is_equal(16)
	for point in circle:
		assert_float(point.distance_to(Vector2(10.0, 10.0))).is_equal_approx(25.0, 0.001)


# --- Containment is exact along walls ----------------------------------------
#
# A sweep lays long rows of vertices along every wall face. The engine's own
# point in polygon test miscounts when its diagonal test line passes through one
# of them, and over two rooms at the art pass scale it reported 26 sampled points
# as in sight that were behind walls. These are some of those points.


func _two_rooms() -> PackedVector2Array:
	var rects: Array[Rect2] = []
	for wall in RoomGeometry.perimeter_walls(RoomSide.Side.EAST, ROOM, 32, 64):
		rects.append(wall)
	for wall in RoomGeometry.perimeter_walls(RoomSide.Side.WEST, ROOM, 32, 64):
		rects.append(Rect2(wall.position + Vector2(ROOM.x, 0), wall.size))
	rects.append(Rect2(128, 112, 32, 32))
	return WallGeometry.segments_for(rects)


func _assert_hidden_behind_walls(viewer: Vector2, points: Array[Vector2]) -> void:
	var segments: PackedVector2Array = _two_rooms()
	var polygon: PackedVector2Array = VisibilityPolygon.compute(viewer, segments, 380.0)
	var angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(viewer, polygon)
	for point in points:
		# The premise first, so the test cannot pass on a point that was visible.
		assert_bool(Occlusion.has_line_of_sight(viewer, point, segments)).is_false()
		(
			assert_bool(VisibilityPolygon.contains(polygon, point))
			. override_failure_message("contains leaked %s from %s" % [point, viewer])
			. is_false()
		)
		(
			assert_bool(VisibilityPolygon.contains_in_sweep(viewer, polygon, angles, point))
			. override_failure_message("contains_in_sweep leaked %s from %s" % [point, viewer])
			. is_false()
		)


func test_points_the_engine_misjudged_from_a_doorway_stay_hidden() -> void:
	var points: Array[Vector2] = [
		Vector2(416.5, 176.5),
		Vector2(419.5, 179.5),
		Vector2(438.5, 89.5),
		Vector2(435.5, 92.5),
		Vector2(348.5, 108.5),
		Vector2(333.5, 194.5),
	]
	_assert_hidden_behind_walls(Vector2(384, 144), points)


func test_a_point_the_engine_misjudged_in_the_next_room_stays_hidden() -> void:
	var points: Array[Vector2] = [Vector2(388.5, 118.5), Vector2(201.5, -26.5)]
	_assert_hidden_behind_walls(Vector2(60, 60), points)


func test_sweep_containment_agrees_with_line_of_sight() -> void:
	# Ground truth is the sight line itself. Samples right against a wall or a
	# corner, or out at the ragged edge of view distance, are skipped: there the
	# sweep is an approximation by design, and nothing here is about that.
	var segments: PackedVector2Array = _two_rooms()
	var radius: float = 380.0
	var safe_reach: float = radius * cos(PI / VisibilityPolygon.DEFAULT_BOUNDARY_RAYS) - 2.0
	var disagreements: Array[String] = []

	for viewer in [Vector2(256, 176), Vector2(384, 144), Vector2(60, 60)]:
		var polygon: PackedVector2Array = VisibilityPolygon.compute(viewer, segments, radius)
		var angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(viewer, polygon)
		var nearby: PackedVector2Array = Occlusion.cull_to_radius(viewer, segments, radius)
		for y in range(-30, ROOM.y + 30, 7):
			for x in range(-30, ROOM.x * 2 + 30, 7):
				var point: Vector2 = Vector2(x, y) + Vector2(0.37, 0.61)
				if viewer.distance_to(point) > safe_reach:
					continue
				if _near_geometry(viewer, point, nearby):
					continue
				var truth: bool = Occlusion.has_line_of_sight(viewer, point, nearby)
				if VisibilityPolygon.contains_in_sweep(viewer, polygon, angles, point) != truth:
					disagreements.append("%s from %s" % [point, viewer])

	(
		assert_array(disagreements)
		. override_failure_message(
			"sweep containment disagreed with line of sight at %s" % [disagreements.slice(0, 5)]
		)
		. is_empty()
	)


## Whether [param point] is within a pixel of a wall, or its sight line passes
## within a pixel of a wall corner.
func _near_geometry(viewer: Vector2, point: Vector2, segments: PackedVector2Array) -> bool:
	var index: int = 0
	while index + 1 < segments.size():
		var a: Vector2 = segments[index]
		var b: Vector2 = segments[index + 1]
		if point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) < 1.0:
			return true
		if a.distance_to(Geometry2D.get_closest_point_to_segment(a, viewer, point)) < 1.0:
			return true
		index += 2
	return false


func test_sweep_containment_holds_the_viewer_and_rejects_empty_polygons() -> void:
	var polygon: PackedVector2Array = VisibilityPolygon.compute(Vector2.ZERO, _pillar(), 200.0)
	var angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(Vector2.ZERO, polygon)
	(
		assert_bool(
			VisibilityPolygon.contains_in_sweep(Vector2.ZERO, polygon, angles, Vector2.ZERO)
		)
		. is_true()
	)

	var empty: PackedVector2Array = PackedVector2Array()
	var none: PackedFloat64Array = PackedFloat64Array()
	(
		assert_bool(VisibilityPolygon.contains_in_sweep(Vector2.ZERO, empty, none, Vector2.ONE))
		. is_false()
	)


func test_sweep_angles_only_ever_rise() -> void:
	var viewer: Vector2 = Vector2(256, 176)
	var polygon: PackedVector2Array = VisibilityPolygon.compute(viewer, _two_rooms(), 380.0)
	var angles: PackedFloat64Array = VisibilityPolygon.sweep_angles(viewer, polygon)
	for index in range(1, angles.size()):
		assert_float(angles[index]).is_greater_equal(angles[index - 1])
	assert_float(angles[angles.size() - 1] - angles[0]).is_less_equal(TAU + 0.01)


func test_a_viewer_level_with_a_corner_sees_nothing_behind_it() -> void:
	# Standing in the doorway at y = 144, exactly level with the bottom edge of the
	# pillar to the west. The rays either side of the angle seam used to land on
	# opposite sides of that corner and the polygon joined them straight across the
	# ground behind the pillar.
	var viewer: Vector2 = Vector2(384, 144)
	var behind: Array[Vector2] = [
		Vector2(124.37, 124.61), Vector2(138.37, 124.61), Vector2(100.0, 140.0)
	]
	_assert_hidden_behind_walls(viewer, behind)


func test_the_sweep_is_in_bearing_order_across_the_seam() -> void:
	var viewer: Vector2 = Vector2(384, 144)
	var polygon: PackedVector2Array = VisibilityPolygon.compute(viewer, _two_rooms(), 380.0)
	for index in range(1, polygon.size()):
		assert_float((polygon[index] - viewer).angle()).is_greater_equal(
			(polygon[index - 1] - viewer).angle() - 0.000001
		)
