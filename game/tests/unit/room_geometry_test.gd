extends GdUnitTestSuite
## Guards generated room geometry, and specifically that a doorway gap exists
## where a door is and nowhere else.

const CELL: Vector2i = Vector2i(192, 144)
const THICKNESS: int = 8
const DOOR_WIDTH: int = 32


func _walls(door_mask: int) -> Array[Rect2]:
	return RoomGeometry.perimeter_walls(door_mask, CELL, THICKNESS, DOOR_WIDTH)


## Whether any wall covers [param point].
func _covered(walls: Array[Rect2], point: Vector2) -> bool:
	for wall in walls:
		if wall.has_point(point):
			return true
	return false


func test_a_sealed_cell_is_walled_on_every_side() -> void:
	var walls: Array[Rect2] = _walls(RoomSide.NONE)

	assert_bool(_covered(walls, Vector2(96.0, 4.0))).is_true()
	assert_bool(_covered(walls, Vector2(96.0, 140.0))).is_true()
	assert_bool(_covered(walls, Vector2(4.0, 72.0))).is_true()
	assert_bool(_covered(walls, Vector2(188.0, 72.0))).is_true()


func test_the_interior_is_never_walled() -> void:
	var walls: Array[Rect2] = _walls(RoomSide.ALL)
	assert_bool(_covered(walls, Vector2(96.0, 72.0))).is_false()


func test_a_north_door_opens_a_gap_only_on_the_north() -> void:
	var walls: Array[Rect2] = _walls(RoomSide.Side.NORTH)

	# The centre of the north edge is open.
	assert_bool(_covered(walls, Vector2(96.0, 4.0))).is_false()
	# Its corners are still walled.
	assert_bool(_covered(walls, Vector2(20.0, 4.0))).is_true()
	assert_bool(_covered(walls, Vector2(172.0, 4.0))).is_true()
	# Every other side is untouched.
	assert_bool(_covered(walls, Vector2(96.0, 140.0))).is_true()
	assert_bool(_covered(walls, Vector2(4.0, 72.0))).is_true()
	assert_bool(_covered(walls, Vector2(188.0, 72.0))).is_true()


func test_each_side_opens_independently() -> void:
	var checks: Dictionary = {
		RoomSide.Side.NORTH: Vector2(96.0, 4.0),
		RoomSide.Side.SOUTH: Vector2(96.0, 140.0),
		RoomSide.Side.WEST: Vector2(4.0, 72.0),
		RoomSide.Side.EAST: Vector2(188.0, 72.0),
	}
	for side in checks.keys():
		var open_walls: Array[Rect2] = _walls(side)
		(
			assert_bool(_covered(open_walls, checks[side]))
			. override_failure_message("side %s should be open" % RoomSide.to_string_mask(side))
			. is_false()
		)

		var closed_walls: Array[Rect2] = _walls(RoomSide.ALL & ~side)
		(
			assert_bool(_covered(closed_walls, checks[side]))
			. override_failure_message("side %s should be walled" % RoomSide.to_string_mask(side))
			. is_true()
		)


func test_the_doorway_gap_is_the_configured_width() -> void:
	var walls: Array[Rect2] = _walls(RoomSide.Side.NORTH)
	var open_span: int = 0
	for x in range(0, CELL.x):
		if not _covered(walls, Vector2(float(x) + 0.5, 4.0)):
			open_span += 1
	assert_int(open_span).is_equal(DOOR_WIDTH)


func test_neighbouring_cells_cut_their_gaps_at_the_same_place() -> void:
	# The whole point of generating perimeters: a room opening east and the room
	# to its east opening west must leave a passage that lines up.
	var east_opening: Array[Rect2] = _walls(RoomSide.Side.EAST)
	var west_opening: Array[Rect2] = _walls(RoomSide.Side.WEST)

	for y in range(0, CELL.y):
		var probe: float = float(y) + 0.5
		var left_open: bool = not _covered(east_opening, Vector2(188.0, probe))
		var right_open: bool = not _covered(west_opening, Vector2(4.0, probe))
		assert_bool(left_open).override_failure_message("gaps disagree at y=%d" % y).is_equal(
			right_open
		)


func test_door_offsets_sit_on_the_cell_boundary() -> void:
	assert_vector(RoomGeometry.door_offset(RoomSide.Side.NORTH, CELL)).is_equal(Vector2(96.0, 0.0))
	assert_vector(RoomGeometry.door_offset(RoomSide.Side.SOUTH, CELL)).is_equal(
		Vector2(96.0, 144.0)
	)
	assert_vector(RoomGeometry.door_offset(RoomSide.Side.WEST, CELL)).is_equal(Vector2(0.0, 72.0))
	assert_vector(RoomGeometry.door_offset(RoomSide.Side.EAST, CELL)).is_equal(Vector2(192.0, 72.0))


func test_a_doors_offset_lands_in_its_own_gap() -> void:
	for side in RoomSide.ORDER:
		var walls: Array[Rect2] = _walls(side)
		var offset: Vector2 = RoomGeometry.door_offset(side, CELL)
		# Nudged inward, because the offset itself sits exactly on the boundary.
		var inside: Vector2 = offset - Vector2(RoomSide.offset(side)) * 4.0
		(
			assert_bool(_covered(walls, inside))
			. override_failure_message(
				"the %s doorway is walled shut" % RoomSide.to_string_mask(side)
			)
			. is_false()
		)


func test_a_door_panel_spans_both_wall_bands() -> void:
	# A shut door must be solid all the way through the passage, or a sliver of
	# the next room shows past its edge.
	var vertical: Rect2 = RoomGeometry.door_panel(RoomSide.Side.NORTH, THICKNESS, DOOR_WIDTH)
	assert_float(vertical.size.x).is_equal_approx(float(DOOR_WIDTH), 0.001)
	assert_float(vertical.size.y).is_equal_approx(float(THICKNESS) * 2.0, 0.001)

	var horizontal: Rect2 = RoomGeometry.door_panel(RoomSide.Side.EAST, THICKNESS, DOOR_WIDTH)
	assert_float(horizontal.size.x).is_equal_approx(float(THICKNESS) * 2.0, 0.001)
	assert_float(horizontal.size.y).is_equal_approx(float(DOOR_WIDTH), 0.001)


func test_wall_pieces_never_overlap_each_other() -> void:
	# Duplicate segments would be fed into the visibility sweep for no benefit.
	var walls: Array[Rect2] = _walls(RoomSide.ALL)
	for a in walls.size():
		for b in range(a + 1, walls.size()):
			(
				assert_bool(walls[a].intersects(walls[b]))
				. override_failure_message("wall %s overlaps %s" % [walls[a], walls[b]])
				. is_false()
			)


func test_the_interior_rectangle_excludes_the_walls() -> void:
	var interior: Rect2 = RoomGeometry.interior(CELL, THICKNESS)
	assert_vector(interior.position).is_equal(Vector2(8.0, 8.0))
	assert_vector(interior.size).is_equal(Vector2(176.0, 128.0))


func test_a_side_door_is_halved_across_the_passage() -> void:
	# East and west doors run along x, so the halves sit left and right.
	var panel: Rect2 = RoomGeometry.door_panel(RoomSide.Side.EAST, 32, 64)
	var halves: Array[Rect2] = RoomGeometry.door_halves(panel, RoomSide.Side.EAST)

	assert_int(halves.size()).is_equal(2)
	assert_that(halves[0]).is_equal(Rect2(-32, -32, 32, 64))
	assert_that(halves[1]).is_equal(Rect2(0, -32, 32, 64))


func test_a_north_door_is_halved_above_and_below_the_boundary() -> void:
	var panel: Rect2 = RoomGeometry.door_panel(RoomSide.Side.NORTH, 32, 64)
	var halves: Array[Rect2] = RoomGeometry.door_halves(panel, RoomSide.Side.NORTH)

	assert_that(halves[0]).is_equal(Rect2(-32, -32, 64, 32))
	assert_that(halves[1]).is_equal(Rect2(-32, 0, 64, 32))


func test_door_halves_cover_the_panel_exactly() -> void:
	# A shut door blocks movement and the sweep as one panel, so its halves must
	# add up to that panel with nothing missing and nothing overlapping.
	for side in RoomSide.ORDER:
		var panel: Rect2 = RoomGeometry.door_panel(side, 8, 32)
		var halves: Array[Rect2] = RoomGeometry.door_halves(panel, side)
		assert_that(halves[0].merge(halves[1])).is_equal(panel)
		assert_float(halves[0].get_area() + halves[1].get_area()).is_equal(panel.get_area())
		assert_bool(halves[0].intersects(halves[1])).is_false()
