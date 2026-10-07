extends GdUnitTestSuite
## The floor as a client has been shown it (decision 0053): tiles taken in once, merged into few
## rectangles piece by piece, and a whole real floor rebuilt from its tiles exactly.

const WALL: int = GroundGrid.Kind.WALL
const FLOOR: int = GroundGrid.Kind.FLOOR
const PIT: int = GroundGrid.Kind.PIT


func _learn(ground: KnownGround, tiles: Array[Vector2i], kind: int) -> Array[Vector2i]:
	var flat: PackedInt32Array = PackedInt32Array()
	var kinds: PackedByteArray = PackedByteArray()
	for tile in tiles:
		flat.append(tile.x)
		flat.append(tile.y)
		kinds.append(kind)
	return ground.learn(flat, kinds)


func _block(from: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for y in range(from.y, from.y + size.y):
		for x in range(from.x, from.x + size.x):
			tiles.append(Vector2i(x, y))
	return tiles


func test_tiles_are_taken_in_once_and_each_changed_piece_said_once() -> void:
	var ground: KnownGround = KnownGround.new()
	var changed: Array[Vector2i] = _learn(ground, _block(Vector2i(0, 0), Vector2i(3, 2)), WALL)
	assert_array(changed).is_equal([Vector2i(0, 0)])
	assert_int(ground.size()).is_equal(6)
	assert_int(ground.kind_at(Vector2i(2, 1))).is_equal(WALL)
	assert_int(ground.kind_at(Vector2i(5, 5))).is_equal(GroundGrid.Kind.NONE)
	# Told again, nothing changes; told something that is not a kind, nothing is taken.
	assert_array(_learn(ground, [Vector2i(1, 1)], WALL)).is_empty()
	assert_array(_learn(ground, [Vector2i(9, 9)], 77)).is_empty()
	assert_int(ground.size()).is_equal(6)


func test_a_block_of_one_kind_is_one_rectangle_and_an_l_is_two() -> void:
	var ground: KnownGround = KnownGround.new()
	_learn(ground, _block(Vector2i(2, 3), Vector2i(3, 2)), WALL)
	var walls: Array[Rect2] = ground.shape_of_piece(Vector2i.ZERO).walls
	assert_array(walls).is_equal([Rect2(64, 96, 96, 64)])

	var bent: KnownGround = KnownGround.new()
	_learn(bent, _block(Vector2i(0, 0), Vector2i(4, 1)), WALL)
	_learn(bent, _block(Vector2i(0, 1), Vector2i(1, 3)), WALL)
	var rects: Array[Rect2] = bent.shape_of_piece(Vector2i.ZERO).walls
	assert_int(rects.size()).is_equal(2)
	var area: float = 0.0
	for rect in rects:
		area += rect.get_area()
	assert_float(area).is_equal(7.0 * 32.0 * 32.0)


func test_each_kind_keeps_to_its_own_rectangles() -> void:
	var ground: KnownGround = KnownGround.new()
	_learn(ground, _block(Vector2i(0, 0), Vector2i(4, 4)), FLOOR)
	_learn(ground, _block(Vector2i(1, 1), Vector2i(2, 2)), PIT)
	var shape: FloorShape = ground.shape_of_piece(Vector2i.ZERO)
	assert_array(shape.pits).is_equal([Rect2(32, 32, 64, 64)])
	assert_array(shape.walls).is_empty()
	var floor_area: float = 0.0
	for rect in shape.floors:
		floor_area += rect.get_area()
	assert_float(floor_area).is_equal(12.0 * 32.0 * 32.0)


func test_pieces_are_a_rooms_cell_across_even_below_zero() -> void:
	var ground: KnownGround = KnownGround.new()
	# The last tile of piece (0, 0), the first of (1, 0), and one left of the origin.
	var changed: Array[Vector2i] = _learn(
		ground, [Vector2i(23, 0), Vector2i(24, 0), Vector2i(-1, -1)], WALL
	)
	assert_array(changed).contains_exactly_in_any_order(
		[Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, -1)]
	)
	assert_array(ground.shape_of_piece(Vector2i(1, 0)).walls).is_equal([Rect2(768, 0, 32, 32)])
	assert_array(ground.shape_of_piece(Vector2i(-1, -1)).walls).is_equal([Rect2(-32, -32, 32, 32)])
	assert_int(ground.pieces().size()).is_equal(3)


func test_a_whole_real_floor_comes_back_tile_for_tile() -> void:
	var config: FloorConfig = BiomeLadder.load_default().config_for(1)
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, DeterministicRng.new(424242).derive("dungeon"), 1, 424242
	)
	assert_bool(result.is_ok()).is_true()
	var truth: GroundGrid = GroundGrid.new(FloorBuilder.shape_of(result.plan, config))
	var ground: KnownGround = KnownGround.new(truth.get_tile_size())
	var bounds: Rect2i = truth.get_bounds()
	var flat: PackedInt32Array = PackedInt32Array()
	var kinds: PackedByteArray = PackedByteArray()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var kind: int = truth.kind_at(Vector2i(x, y))
			if kind != GroundGrid.Kind.NONE:
				flat.append_array([x, y])
				kinds.append(kind)
	ground.learn(flat, kinds)

	# Rebuilt piece by piece, as a client builds it, the floor is the floor.
	var walls: Array[Rect2] = []
	var floors: Array[Rect2] = []
	var pits: Array[Rect2] = []
	var bridges: Array[Rect2] = []
	var stairs: Array[Rect2] = []
	for piece in ground.pieces():
		var shape: FloorShape = ground.shape_of_piece(piece)
		walls.append_array(shape.walls)
		floors.append_array(shape.floors)
		pits.append_array(shape.pits)
		bridges.append_array(shape.bridges)
		stairs.append_array(shape.stairs)
	var rebuilt_shape: FloorShape = FloorShape.new(walls, floors, pits, bridges, ground.tile_size)
	rebuilt_shape.stairs = stairs
	var rebuilt: GroundGrid = GroundGrid.new(rebuilt_shape)
	var differ: int = 0
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			if truth.kind_at(Vector2i(x, y)) != rebuilt.kind_at(Vector2i(x, y)):
				differ += 1
	assert_int(differ).is_equal(0)
	# And merged: far fewer rectangles than tiles.
	assert_int(walls.size()).is_less(ground.size() / 10)
