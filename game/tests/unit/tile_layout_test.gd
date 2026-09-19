extends GdUnitTestSuite
## Which tile goes where, and that the art never leaves its rectangle.
##
## A wall tile drawn outside a wall would show a wall where the player can walk and
## see, and a floor tile under a wall would show floor where nothing can stand. The
## darkness system is built on what is drawn and what blocks sight being the same
## shape, so that is asserted cell by cell on real generated floors, not only on
## hand made rooms.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const TILE: int = 16


## One room, 384 by 288, with 32 pixel walls and no doors.
func _room(interior: Array[Rect2] = []) -> Dictionary:
	var walls: Array[Rect2] = RoomGeometry.perimeter_walls(
		RoomSide.NONE, Vector2i(384, 288), 32, 64
	)
	walls.append_array(interior)
	var floors: Array[Rect2] = [RoomGeometry.interior(Vector2i(384, 288), 32)]
	return {"walls": walls, "floors": floors}


func _layout(room: Dictionary, seed_value: int = 1) -> TileLayout.Layout:
	return TileLayout.build(room["walls"], room["floors"], seed_value, TILE)


func _is_face_lower(coords: Vector2i) -> bool:
	return coords.y == TilePainter.WALL_ROW and coords.x < TilePainter.FACE_UPPER


func _is_face_upper(coords: Vector2i) -> bool:
	return (
		coords.y == TilePainter.WALL_ROW
		and coords.x >= TilePainter.FACE_UPPER
		and coords.x < TilePainter.CAP
	)


# --- Tile choice ------------------------------------------------------------------


func test_a_north_wall_shows_an_upper_then_a_lower_face() -> void:
	var layout: TileLayout.Layout = _layout(_room())
	var column: int = 10
	assert_bool(_is_face_upper(layout.faces[Vector2i(column, 0)])).is_true()
	assert_bool(_is_face_lower(layout.faces[Vector2i(column, 1)])).is_true()
	assert_bool(layout.tops.has(Vector2i(column, 0))).is_false()


func test_south_and_side_walls_show_their_tops() -> void:
	var layout: TileLayout.Layout = _layout(_room())
	# South wall, both rows.
	assert_bool(layout.tops.has(Vector2i(10, 16))).is_true()
	assert_bool(layout.tops.has(Vector2i(10, 17))).is_true()
	# West and east walls, halfway down.
	assert_bool(layout.tops.has(Vector2i(0, 8))).is_true()
	assert_bool(layout.tops.has(Vector2i(1, 8))).is_true()
	assert_bool(layout.tops.has(Vector2i(23, 8))).is_true()
	assert_bool(layout.faces.has(Vector2i(1, 8))).is_false()


func test_a_two_tile_pillar_shows_a_whole_face() -> void:
	var pillar: Array[Rect2] = [Rect2(128, 112, 32, 32)]
	var layout: TileLayout.Layout = _layout(_room(pillar))
	assert_bool(_is_face_upper(layout.faces[Vector2i(8, 7)])).is_true()
	assert_bool(_is_face_lower(layout.faces[Vector2i(8, 8)])).is_true()


func test_a_one_tile_block_shows_only_a_lower_face() -> void:
	var block: Array[Rect2] = [Rect2(128, 112, 32, 16)]
	var layout: TileLayout.Layout = _layout(_room(block))
	assert_bool(_is_face_lower(layout.faces[Vector2i(8, 7)])).is_true()


func test_edges_mark_exactly_the_sides_that_open_onto_floor() -> void:
	var layout: TileLayout.Layout = _layout(_room())
	# The inner row of the north wall opens south; the outer row opens nowhere.
	assert_that(layout.edges[Vector2i(10, 1)]).is_equal(
		TilePainter.edge_coords(TilePainter.OPEN_SOUTH)
	)
	assert_bool(layout.edges.has(Vector2i(10, 0))).is_false()
	# The west wall's inner column opens east.
	assert_that(layout.edges[Vector2i(1, 8)]).is_equal(
		TilePainter.edge_coords(TilePainter.OPEN_EAST)
	)
	# The room's inner corner touches floor only diagonally, so it has no edge.
	assert_bool(layout.edges.has(Vector2i(1, 1))).is_false()


func test_a_pillar_corner_opens_two_ways() -> void:
	var pillar: Array[Rect2] = [Rect2(128, 112, 32, 32)]
	var layout: TileLayout.Layout = _layout(_room(pillar))
	assert_that(layout.edges[Vector2i(8, 7)]).is_equal(
		TilePainter.edge_coords(TilePainter.OPEN_NORTH | TilePainter.OPEN_WEST)
	)
	assert_that(layout.edges[Vector2i(9, 8)]).is_equal(
		TilePainter.edge_coords(TilePainter.OPEN_SOUTH | TilePainter.OPEN_EAST)
	)


func test_the_same_seed_wears_the_same_tiles() -> void:
	var room: Dictionary = _room()
	assert_that(_layout(room, 5).floor).is_equal(_layout(room, 5).floor)
	assert_that(_layout(room, 5).tops).is_equal(_layout(room, 5).tops)


func test_a_different_seed_wears_different_tiles() -> void:
	var room: Dictionary = _room()
	assert_bool(_layout(room, 5).floor == _layout(room, 6).floor).is_false()


func test_most_slabs_are_plain() -> void:
	var plain: int = 0
	var total: int = 0
	for y in 50:
		for x in 50:
			total += 1
			if TileLayout.floor_variant(3, Vector2i(x, y)) < 5:
				plain += 1
	assert_float(float(plain) / float(total)).is_between(0.85, 0.95)


# --- Pits and stains ----------------------------------------------------------------


func test_a_pit_replaces_the_floor_and_shows_its_lip_on_the_top_row() -> void:
	var room: Dictionary = _room()
	var pits: Array[Rect2] = [Rect2(160, 128, 64, 48)]
	var layout: TileLayout.Layout = TileLayout.build(room["walls"], room["floors"], 1, TILE, pits)

	for y in range(8, 11):
		for x in range(10, 14):
			var cell: Vector2i = Vector2i(x, y)
			assert_bool(layout.floor.has(cell)).is_false()
			var expected: Vector2i = (
				TilePainter.pit_lip_coords() if y == 8 else TilePainter.pit_coords()
			)
			assert_that(layout.pits.get(cell)).is_equal(expected)
	assert_int(layout.pits.size()).is_equal(12)
	# The floor around it is untouched.
	assert_bool(layout.floor.has(Vector2i(9, 8))).is_true()
	assert_bool(layout.floor.has(Vector2i(10, 11))).is_true()


func test_a_wall_above_a_pit_still_shows_its_face() -> void:
	# A pit is open space. The brick face above it is there to be seen.
	var room: Dictionary = _room()
	var pits: Array[Rect2] = [Rect2(160, 32, 64, 32)]
	var layout: TileLayout.Layout = TileLayout.build(room["walls"], room["floors"], 1, TILE, pits)
	assert_bool(_is_face_lower(layout.faces[Vector2i(10, 1)])).is_true()
	assert_bool(layout.edges.has(Vector2i(10, 1))).is_true()


func test_a_pit_is_never_laid_inside_a_wall() -> void:
	var room: Dictionary = _room()
	var pits: Array[Rect2] = [Rect2(0, 128, 64, 32)]
	var layout: TileLayout.Layout = TileLayout.build(room["walls"], room["floors"], 1, TILE, pits)
	assert_bool(layout.pits.has(Vector2i(0, 8))).is_false()
	assert_bool(layout.pits.has(Vector2i(1, 8))).is_false()
	assert_bool(layout.pits.has(Vector2i(2, 8))).is_true()


func test_stains_land_only_on_floor_and_only_as_often_as_asked() -> void:
	var room: Dictionary = _room()
	var pits: Array[Rect2] = [Rect2(160, 128, 64, 48)]
	var areas: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(Rect2(Vector2.ZERO, Vector2(384, 288)), 0.3)
	]
	var layout: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 9, TILE, pits, areas
	)
	for cell: Vector2i in layout.decals.keys():
		assert_bool(layout.floor.has(cell)).is_true()
		assert_int(layout.decals[cell].y).is_equal(TilePainter.PIT_ROW)
		assert_int(layout.decals[cell].x).is_greater_equal(TilePainter.DECAL)
	var rate: float = float(layout.decals.size()) / float(layout.floor.size())
	assert_float(rate).is_between(0.22, 0.38)


func test_stains_are_mostly_blood() -> void:
	var room: Dictionary = _room()
	var areas: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(RoomGeometry.interior(Vector2i(384, 288), 32), 0.5)
	]
	var layout: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 4, TILE, [], areas
	)
	var blood: int = 0
	for coords: Vector2i in layout.decals.values():
		if coords.x < TilePainter.DECAL + TilePainter.BLOOD_VARIANTS:
			blood += 1
	assert_float(float(blood) / float(layout.decals.size())).is_between(0.5, 0.7)


func test_a_clean_room_has_no_stains_and_stains_follow_the_seed() -> void:
	var room: Dictionary = _room()
	var clean: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(RoomGeometry.interior(Vector2i(384, 288), 32), 0.0)
	]
	var none: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 4, TILE, [], clean
	)
	assert_int(none.decals.size()).is_equal(0)

	var dirty: Array[TileLayout.DecalArea] = [
		TileLayout.DecalArea.new(RoomGeometry.interior(Vector2i(384, 288), 32), 0.2)
	]
	var first: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 4, TILE, [], dirty
	)
	var again: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 4, TILE, [], dirty
	)
	var other: TileLayout.Layout = TileLayout.build(
		room["walls"], room["floors"], 5, TILE, [], dirty
	)
	assert_that(again.decals).is_equal(first.decals)
	assert_bool(other.decals == first.decals).is_false()


# --- Art never leaves its rectangle, on real floors ---------------------------------


func test_generated_floors_draw_walls_only_on_walls_and_floor_only_on_floor() -> void:
	var config: FloorConfig = load(CONFIG_PATH) as FloorConfig
	for seed_value in [3, 17, 58]:
		var plan: FloorPlan = (
			FloorGenerator.generate(config, DeterministicRng.new(seed_value), 1).plan
		)
		var walls: Array[Rect2] = FloorBuilder._wall_rects(plan, config)
		var floors: Array[Rect2] = _floor_rects(plan, config)
		var layout: TileLayout.Layout = TileLayout.build(walls, floors, plan.plan_seed, TILE)

		var wall_cells: Dictionary = _cells(walls)
		var drawn_walls: Dictionary = {}
		for layer in [layout.faces, layout.tops]:
			for cell: Vector2i in layer.keys():
				(
					assert_bool(wall_cells.has(cell))
					. override_failure_message(
						"seed %d drew wall at %s where there is none" % [seed_value, cell]
					)
					. is_true()
				)
				drawn_walls[cell] = true
		for cell: Vector2i in layout.floor.keys():
			(
				assert_bool(wall_cells.has(cell))
				. override_failure_message(
					"seed %d drew floor under a wall at %s" % [seed_value, cell]
				)
				. is_false()
			)
		# And every wall cell is drawn as something.
		assert_int(drawn_walls.size()).is_equal(wall_cells.size())


func _floor_rects(plan: FloorPlan, config: FloorConfig) -> Array[Rect2]:
	var floors: Array[Rect2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		floors.append(Rect2(origin + interior.position, interior.size))
		for side in RoomSide.to_array(room.door_mask):
			var centre: Vector2 = origin + RoomGeometry.door_offset(side, plan.cell_size)
			var panel: Rect2 = RoomGeometry.door_panel(
				side, config.wall_thickness, config.door_width
			)
			floors.append(Rect2(centre + panel.position, panel.size))
	return floors


## Every tile cell whose area lies wholly inside one of [param rects].
func _cells(rects: Array[Rect2]) -> Dictionary:
	var cells: Dictionary = {}
	for rect in rects:
		for y in range(int(rect.position.y) / TILE, int(rect.end.y) / TILE):
			for x in range(int(rect.position.x) / TILE, int(rect.end.x) / TILE):
				if rect.encloses(Rect2(x * TILE, y * TILE, TILE, TILE)):
					cells[Vector2i(x, y)] = true
	return cells
