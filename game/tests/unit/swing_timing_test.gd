extends GdUnitTestSuite
## A swing as the 3D view reads it: how far through, when it can land, and where in an
## attack clip that puts the model.


func _attack(windup: float, active: float, recovery: float) -> AttackDefinition:
	var attack: AttackDefinition = AttackDefinition.new()
	attack.windup = windup
	attack.active = active
	attack.recovery = recovery
	return attack


func test_a_swing_is_told_as_how_far_through_and_when_its_window_opens_and_shuts() -> void:
	var attack: AttackDefinition = _attack(0.3, 0.1, 0.6)
	var timing: Vector3 = SwingTiming.of(attack, 0.25)
	assert_vector(timing).is_equal_approx(Vector3(0.25, 0.3, 0.4), Vector3.ONE * 0.0001)
	assert_bool(SwingTiming.is_swinging(timing)).is_true()
	# It never runs past its end, however late it is asked.
	assert_float(SwingTiming.of(attack, 5.0).x).is_equal(1.0)


func test_no_attack_is_no_swing() -> void:
	assert_bool(SwingTiming.is_swinging(SwingTiming.of(null, 0.4))).is_false()
	assert_float(SwingTiming.clip_time(SwingTiming.of(null, 0.4), 0.8, 3.0)).is_equal(0.0)


func test_a_clip_s_blow_lands_in_the_middle_of_the_window_the_blow_can_land_in() -> void:
	var timing: Vector3 = Vector3(0.35, 0.3, 0.4)
	assert_float(SwingTiming.clip_time(timing, 0.86, 3.2)).is_equal_approx(0.86, 0.0001)
	# One pace throughout: halfway to the blow is halfway through the clip's run up to it.
	timing.x = 0.175
	assert_float(SwingTiming.clip_time(timing, 0.86, 3.2)).is_equal_approx(0.43, 0.0001)


func test_a_clip_longer_than_its_swing_is_left_where_the_swing_ends() -> void:
	# The pace that lands the blow carries the clip on after it at the same speed, and the
	# rest of a long recovery is never reached.
	var timing: Vector3 = Vector3(1.0, 0.3, 0.4)
	assert_float(SwingTiming.clip_time(timing, 0.86, 3.2)).is_equal_approx(0.86 / 0.35, 0.0001)
	# A short clip stops at its own end.
	assert_float(SwingTiming.clip_time(timing, 0.86, 1.0)).is_equal(1.0)


func test_a_clip_with_no_blow_noted_plays_through_with_the_swing() -> void:
	assert_float(SwingTiming.clip_time(Vector3(0.5, 0.3, 0.4), 0.0, 2.0)).is_equal(1.0)
