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


func test_a_wall_face_buried_in_another_wall_is_left_out() -> void:
	# Rooms in the reference shape language are built from many small rectangles
	# set against each other, and a third of the edges that produces have stone on
	# both sides. A sweep costs the square of the segments near the viewer, so
	# carrying edges nothing can ever see is the most expensive kind of nothing.
	var band: Rect2 = Rect2(0.0, 0.0, 128.0, 32.0)
	var step: Rect2 = Rect2(32.0, 32.0, 48.0, 32.0)
	var segments: PackedVector2Array = Occlusion.rects_to_segments([band, step])

	# Seven edges, not eight: the step's top runs along the band's underside.
	assert_int(segments.size()).is_equal(14)
	assert_bool(_has_edge(segments, Vector2(32.0, 32.0), Vector2(80.0, 32.0))).is_false()
	assert_bool(_has_edge(segments, Vector2(32.0, 64.0), Vector2(32.0, 32.0))).is_true()


func test_nothing_is_left_out_of_a_wall_standing_on_its_own() -> void:
	var alone: PackedVector2Array = Occlusion.rects_to_segments([Rect2(0.0, 0.0, 32.0, 32.0)])
	assert_int(alone.size()).is_equal(8)

	# Nor when two walls only touch at a corner, where neither covers the other.
	var diagonal: Array[Rect2] = [Rect2(0.0, 0.0, 32.0, 32.0), Rect2(32.0, 32.0, 32.0, 32.0)]
	assert_int(Occlusion.rects_to_segments(diagonal).size()).is_equal(16)


func test_a_buried_edge_changes_no_sight_line() -> void:
	# The point of dropping them: a ray that would have ended on a buried edge has
	# to cross the face of whatever buries it first, and that face is still here.
	var rects: Array[Rect2] = [
		Rect2(0.0, 0.0, 128.0, 32.0), Rect2(32.0, 32.0, 48.0, 32.0), Rect2(96.0, 32.0, 32.0, 96.0)
	]
	var full: PackedVector2Array = PackedVector2Array()
	for rect in rects:
		full.append_array(Occlusion.rect_to_segments(rect))
	var culled: PackedVector2Array = Occlusion.rects_to_segments(rects)

	for x in range(-40, 180, 7):
		for y in range(-40, 180, 7):
			var from: Vector2 = Vector2(x, y)
			var to: Vector2 = Vector2(160.0 - float(y), 160.0 - float(x))
			(
				assert_bool(Occlusion.has_line_of_sight(from, to, culled))
				. override_failure_message(
					"%s to %s reads differently without buried edges" % [from, to]
				)
				. is_equal(Occlusion.has_line_of_sight(from, to, full))
			)


func _has_edge(segments: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	var index: int = 0
	while index + 1 < segments.size():
		var a: Vector2 = segments[index]
		var b: Vector2 = segments[index + 1]
		if (a == from and b == to) or (a == to and b == from):
			return true
		index += 2
	return false
