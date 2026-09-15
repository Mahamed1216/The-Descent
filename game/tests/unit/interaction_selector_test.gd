extends GdUnitTestSuite
## Guards interaction targeting. Standing between two objects must select the
## one being faced rather than whichever is a pixel closer.


func test_no_candidates_returns_none() -> void:
	(
		assert_int(
			InteractionSelector.pick_best_index(
				Vector2.ZERO, Vector2.RIGHT, PackedVector2Array(), 32.0
			)
		)
		. is_equal(InteractionSelector.NONE)
	)


func test_candidate_beyond_range_is_ignored() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(100.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(InteractionSelector.NONE)
	)


func test_single_candidate_in_range_is_selected() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(10.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(0)
	)


func test_facing_beats_a_slightly_closer_candidate() -> void:
	# Index 0 sits just behind the shoulder and is nearer. Index 1 is directly
	# ahead and slightly further. Facing must win.
	var positions: PackedVector2Array = PackedVector2Array([Vector2(-8.0, 0.0), Vector2(12.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(1)
	)


func test_candidate_directly_behind_is_rejected() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(-10.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(InteractionSelector.NONE)
	)


func test_nearest_wins_when_both_are_equally_well_faced() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(20.0, 0.0), Vector2(8.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(1)
	)


func test_zero_facing_weight_selects_purely_by_distance() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(6.0, 6.0), Vector2(12.0, 0.0)])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0, 0.0)
		)
		. is_equal(0)
	)


func test_selection_is_relative_to_the_actor_not_the_origin() -> void:
	var origin: Vector2 = Vector2(500.0, 300.0)
	var positions: PackedVector2Array = PackedVector2Array(
		[Vector2(510.0, 300.0), Vector2(0.0, 0.0)]
	)
	(
		assert_int(InteractionSelector.pick_best_index(origin, Vector2.RIGHT, positions, 32.0))
		. is_equal(0)
	)


func test_zero_facing_falls_back_to_distance_only() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(-6.0, 0.0), Vector2(20.0, 0.0)])
	# With no facing, nothing is behind the actor, so the nearest wins.
	(
		assert_int(InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.ZERO, positions, 32.0))
		. is_equal(0)
	)


func test_candidate_at_the_actor_position_is_selected() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
	(
		assert_int(
			InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 32.0)
		)
		. is_equal(0)
	)


func test_zero_range_selects_nothing() -> void:
	var positions: PackedVector2Array = PackedVector2Array([Vector2(1.0, 0.0)])
	(
		assert_int(InteractionSelector.pick_best_index(Vector2.ZERO, Vector2.RIGHT, positions, 0.0))
		. is_equal(InteractionSelector.NONE)
	)
