extends GdUnitTestSuite
## The map shows the floor's shape where the player has looked, and nothing else.

const TILE: int = 32


## A room four tiles square inside a wall one tile thick, with a pit in one corner.
func _room() -> FloorMap:
	var walls: Array[Rect2] = [
		Rect2(0, 0, 192, 32), Rect2(0, 160, 192, 32), Rect2(0, 0, 32, 192), Rect2(160, 0, 32, 192)
	]
	var floors: Array[Rect2] = [Rect2(0, 0, 192, 192)]
	var pits: Array[Rect2] = [Rect2(128, 128, 32, 32)]
	return FloorMap.new(walls, floors, pits, [], TILE)


func test_a_tile_is_what_the_rectangle_over_its_centre_says() -> void:
	var map: FloorMap = _room()
	assert_int(map.kind_at(Vector2i(0, 0))).is_equal(FloorMap.Kind.WALL)
	assert_int(map.kind_at(Vector2i(2, 2))).is_equal(FloorMap.Kind.FLOOR)
	assert_int(map.kind_at(Vector2i(4, 4))).is_equal(FloorMap.Kind.PIT)
	assert_int(map.kind_at(Vector2i(40, 40))).is_equal(FloorMap.Kind.NONE)


func test_a_bridge_is_ground_even_over_a_pit() -> void:
	var map: FloorMap = FloorMap.new([], [], [Rect2(0, 0, 128, 32)], [Rect2(32, 0, 32, 32)], TILE)
	assert_int(map.kind_at(Vector2i(0, 0))).is_equal(FloorMap.Kind.PIT)
	assert_int(map.kind_at(Vector2i(1, 0))).is_equal(FloorMap.Kind.FLOOR)


func test_a_map_starts_blank() -> void:
	assert_bool(_room().remembered(ExploredMap.new(TILE)).is_empty()).is_true()


func test_seen_ground_and_the_walls_round_it_are_remembered() -> void:
	var map: FloorMap = _room()
	var explored: ExploredMap = ExploredMap.new(TILE)
	explored.mark(Vector2(48, 48))

	var known: Dictionary = map.remembered(explored)
	assert_int(known.get(Vector2i(1, 1), -1)).is_equal(FloorMap.Kind.FLOOR)
	# The walls a player standing on that tile would be looking at.
	assert_int(known.get(Vector2i(0, 0), -1)).is_equal(FloorMap.Kind.WALL)
	assert_int(known.get(Vector2i(1, 0), -1)).is_equal(FloorMap.Kind.WALL)
	# Ground nobody saw, and the wall on the far side of it, are not.
	assert_bool(known.has(Vector2i(3, 3))).is_false()
	assert_bool(known.has(Vector2i(5, 5))).is_false()


func test_memory_of_a_wall_alone_draws_nothing() -> void:
	# A wall is seen from the ground in front of it. Memory that somehow held only
	# the inside of a wall must not put a free piece of floor plan on the map.
	var explored: ExploredMap = ExploredMap.new(TILE)
	explored.mark(Vector2(16, 16))
	assert_bool(_room().remembered(explored).is_empty()).is_true()


func test_growing_the_map_bit_by_bit_matches_drawing_it_all_at_once() -> void:
	var map: FloorMap = _room()
	var explored: ExploredMap = ExploredMap.new(TILE)
	var known: Dictionary = {}
	var read: int = 0
	for point in [Vector2(48, 48), Vector2(80, 48), Vector2(112, 112), Vector2(80, 48)]:
		explored.mark(point)
		map.remember_cells(explored.cells_since(read), explored.get_cell_size(), known)
		read = explored.get_explored_count()

	assert_that(known).is_equal(map.remembered(explored))


func test_only_new_tiles_are_reported_as_added() -> void:
	var map: FloorMap = _room()
	var known: Dictionary = {}
	var cells: Array[Vector2i] = [Vector2i(1, 1)]
	var first: Array[Vector2i] = map.remember_cells(cells, TILE, known)
	assert_array(first).contains([Vector2i(1, 1), Vector2i(0, 0)])
	assert_array(map.remember_cells(cells, TILE, known)).is_empty()


func test_memory_coarser_than_a_tile_covers_every_tile_in_its_cell() -> void:
	var map: FloorMap = _room()
	var explored: ExploredMap = ExploredMap.new(64)
	explored.mark(Vector2(80, 80))
	var known: Dictionary = map.remembered(explored)
	for tile in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)]:
		assert_int(known.get(tile, -1)).is_equal(FloorMap.Kind.FLOOR)
