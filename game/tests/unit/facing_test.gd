extends GdUnitTestSuite
## Guards eight direction facing, including the hysteresis that stops a sprite
## flickering between two diagonals on boundary input.


func test_cardinal_vectors_map_to_cardinal_facings() -> void:
	# Godot 2D screen space: +Y is down, so Vector2.DOWN is south.
	assert_int(Facing.from_vector(Vector2.RIGHT, Facing.Direction.NORTH)).is_equal(
		Facing.Direction.EAST
	)
	assert_int(Facing.from_vector(Vector2.DOWN, Facing.Direction.NORTH)).is_equal(
		Facing.Direction.SOUTH
	)
	assert_int(Facing.from_vector(Vector2.LEFT, Facing.Direction.NORTH)).is_equal(
		Facing.Direction.WEST
	)
	assert_int(Facing.from_vector(Vector2.UP, Facing.Direction.SOUTH)).is_equal(
		Facing.Direction.NORTH
	)


func test_diagonal_vectors_map_to_diagonal_facings() -> void:
	assert_int(Facing.from_vector(Vector2(1.0, 1.0), Facing.Direction.NORTH)).is_equal(
		Facing.Direction.SOUTH_EAST
	)
	assert_int(Facing.from_vector(Vector2(-1.0, 1.0), Facing.Direction.NORTH)).is_equal(
		Facing.Direction.SOUTH_WEST
	)
	assert_int(Facing.from_vector(Vector2(-1.0, -1.0), Facing.Direction.SOUTH)).is_equal(
		Facing.Direction.NORTH_WEST
	)
	assert_int(Facing.from_vector(Vector2(1.0, -1.0), Facing.Direction.SOUTH)).is_equal(
		Facing.Direction.NORTH_EAST
	)


func test_dead_zone_input_keeps_the_previous_facing() -> void:
	# A stick resting slightly off centre must not spin the character.
	assert_int(Facing.from_vector(Vector2(0.01, 0.01), Facing.Direction.WEST)).is_equal(
		Facing.Direction.WEST
	)
	assert_int(Facing.from_vector(Vector2.ZERO, Facing.Direction.NORTH)).is_equal(
		Facing.Direction.NORTH
	)


func test_every_facing_round_trips_through_its_vector() -> void:
	for raw in 8:
		var facing: Facing.Direction = raw as Facing.Direction
		var vector: Vector2 = Facing.to_vector(facing)
		assert_float(vector.length()).is_equal_approx(1.0, 0.001)
		assert_int(Facing.from_vector(vector, Facing.Direction.NORTH)).is_equal(facing)


func test_hysteresis_holds_facing_through_small_wobble() -> void:
	# Input drifting a few degrees off east must not change the facing.
	var nudged: Vector2 = Vector2.RIGHT.rotated(deg_to_rad(20.0))
	assert_int(Facing.from_vector_stable(nudged, Facing.Direction.EAST)).is_equal(
		Facing.Direction.EAST
	)


func test_hysteresis_still_allows_a_deliberate_turn() -> void:
	# A clear turn towards south east must be honoured.
	assert_int(Facing.from_vector_stable(Vector2(1.0, 1.0), Facing.Direction.EAST)).is_equal(
		Facing.Direction.SOUTH_EAST
	)
	# And a full reversal must obviously take effect.
	assert_int(Facing.from_vector_stable(Vector2.LEFT, Facing.Direction.EAST)).is_equal(
		Facing.Direction.WEST
	)


func test_hysteresis_does_not_flip_on_an_exact_boundary() -> void:
	# Exactly between east and south east. Without hysteresis this alternates
	# every frame as floating point noise tips the rounding either way.
	var boundary: Vector2 = Vector2.RIGHT.rotated(Facing.SECTOR * 0.5)
	assert_int(Facing.from_vector_stable(boundary, Facing.Direction.EAST)).is_equal(
		Facing.Direction.EAST
	)
	assert_int(Facing.from_vector_stable(boundary, Facing.Direction.SOUTH_EAST)).is_equal(
		Facing.Direction.SOUTH_EAST
	)


func test_hysteresis_keeps_facing_inside_the_dead_zone() -> void:
	assert_int(Facing.from_vector_stable(Vector2(0.05, 0.0), Facing.Direction.NORTH)).is_equal(
		Facing.Direction.NORTH
	)


func test_sector_distance_wraps_the_short_way_round() -> void:
	(
		assert_float(Facing.sector_distance(Facing.Direction.EAST, Facing.Direction.EAST))
		. is_equal_approx(0.0, 0.001)
	)
	(
		assert_float(Facing.sector_distance(Facing.Direction.EAST, Facing.Direction.NORTH_EAST))
		. is_equal_approx(1.0, 0.001)
	)
	# East to west is four sectors either way.
	(
		assert_float(Facing.sector_distance(Facing.Direction.EAST, Facing.Direction.WEST))
		. is_equal_approx(4.0, 0.001)
	)


func test_cardinal_detection() -> void:
	assert_bool(Facing.is_cardinal(Facing.Direction.NORTH)).is_true()
	assert_bool(Facing.is_cardinal(Facing.Direction.SOUTH)).is_true()
	assert_bool(Facing.is_cardinal(Facing.Direction.NORTH_WEST)).is_false()
	assert_bool(Facing.is_cardinal(Facing.Direction.SOUTH_EAST)).is_false()
