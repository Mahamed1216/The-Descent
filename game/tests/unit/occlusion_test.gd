extends GdUnitTestSuite
## Guards ray and line of sight geometry, the foundation every darkness rule
## is built on.


## A wall running vertically at x = 50, from y = -50 to y = 50.
func _wall() -> PackedVector2Array:
	return PackedVector2Array([Vector2(50.0, -50.0), Vector2(50.0, 50.0)])


func test_ray_hits_a_wall_in_front() -> void:
	var distance: float = Occlusion.ray_hit_distance(Vector2.ZERO, Vector2.RIGHT, _wall(), 200.0)
	assert_float(distance).is_equal_approx(50.0, 0.001)


func test_ray_misses_a_wall_behind() -> void:
	assert_float(Occlusion.ray_hit_distance(Vector2.ZERO, Vector2.LEFT, _wall(), 200.0)).is_equal(
		Occlusion.NO_HIT
	)


func test_ray_misses_when_the_wall_is_too_short() -> void:
	# Aimed above the top of the wall.
	(
		assert_float(Occlusion.ray_hit_distance(Vector2(0.0, -80.0), Vector2.RIGHT, _wall(), 200.0))
		. is_equal(Occlusion.NO_HIT)
	)


func test_ray_respects_max_distance() -> void:
	assert_float(Occlusion.ray_hit_distance(Vector2.ZERO, Vector2.RIGHT, _wall(), 20.0)).is_equal(
		Occlusion.NO_HIT
	)


func test_ray_parallel_to_a_wall_never_hits_it() -> void:
	(
		assert_float(Occlusion.ray_hit_distance(Vector2(50.0, -80.0), Vector2.DOWN, _wall(), 500.0))
		. is_equal(Occlusion.NO_HIT)
	)


func test_ray_returns_the_nearest_of_several_walls() -> void:
	var walls: PackedVector2Array = PackedVector2Array(
		[
			Vector2(90.0, -50.0),
			Vector2(90.0, 50.0),
			Vector2(30.0, -50.0),
			Vector2(30.0, 50.0),
		]
	)
	(
		assert_float(Occlusion.ray_hit_distance(Vector2.ZERO, Vector2.RIGHT, walls, 200.0))
		. is_equal_approx(30.0, 0.001)
	)


func test_line_of_sight_is_clear_across_open_ground() -> void:
	(
		assert_bool(
			Occlusion.has_line_of_sight(Vector2.ZERO, Vector2(100.0, 0.0), PackedVector2Array())
		)
		. is_true()
	)


func test_line_of_sight_is_blocked_by_a_wall_between() -> void:
	assert_bool(Occlusion.has_line_of_sight(Vector2.ZERO, Vector2(100.0, 0.0), _wall())).is_false()


func test_line_of_sight_is_clear_when_the_wall_is_past_the_target() -> void:
	# The wall is at x = 50 and the target is at x = 30, so nothing is between.
	assert_bool(Occlusion.has_line_of_sight(Vector2.ZERO, Vector2(30.0, 0.0), _wall())).is_true()


func test_line_of_sight_to_a_point_on_the_wall_is_not_self_blocked() -> void:
	# An object flush against a wall must still be visible. Without the endpoint
	# epsilon the wall would be judged to block sight of the thing on it.
	assert_bool(Occlusion.has_line_of_sight(Vector2.ZERO, Vector2(50.0, 0.0), _wall())).is_true()


func test_line_of_sight_to_the_same_point_is_clear() -> void:
	(
		assert_bool(Occlusion.has_line_of_sight(Vector2(5.0, 5.0), Vector2(5.0, 5.0), _wall()))
		. is_true()
	)


func test_culling_keeps_only_walls_in_reach() -> void:
	var walls: PackedVector2Array = PackedVector2Array(
		[
			Vector2(10.0, 0.0),
			Vector2(10.0, 10.0),
			Vector2(900.0, 0.0),
			Vector2(900.0, 10.0),
		]
	)
	var kept: PackedVector2Array = Occlusion.cull_to_radius(Vector2.ZERO, walls, 100.0)
	assert_int(kept.size()).is_equal(2)
	assert_vector(kept[0]).is_equal(Vector2(10.0, 0.0))


func test_culling_keeps_a_long_wall_that_passes_nearby() -> void:
	# The endpoints are far away but the wall runs right past the origin, so it
	# must not be discarded.
	var wall: PackedVector2Array = PackedVector2Array([Vector2(-900.0, 20.0), Vector2(900.0, 20.0)])
	assert_int(Occlusion.cull_to_radius(Vector2.ZERO, wall, 100.0).size()).is_equal(2)


func test_rectangle_becomes_four_closed_segments() -> void:
	var segments: PackedVector2Array = Occlusion.rect_to_segments(Rect2(0.0, 0.0, 10.0, 10.0))
	assert_int(segments.size()).is_equal(8)
	# A ray fired at the box from outside must hit its near face.
	(
		assert_float(
			Occlusion.ray_hit_distance(Vector2(-10.0, 5.0), Vector2.RIGHT, segments, 100.0)
		)
		. is_equal_approx(10.0, 0.001)
	)
