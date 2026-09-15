extends GdUnitTestSuite
## Guards the stamina rules that sprinting, dodging and Phase 4 combat rely on.


func _profile() -> StaminaProfile:
	var profile: StaminaProfile = StaminaProfile.new()
	profile.capacity = 100.0
	profile.regen_per_second = 20.0
	profile.regen_delay = 0.5
	profile.recovery_ratio = 0.25
	profile.sprint_cost_per_second = 10.0
	profile.dodge_cost = 25.0
	return profile


func test_pool_starts_full() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	assert_float(pool.get_current()).is_equal_approx(100.0, 0.001)
	assert_float(pool.get_ratio()).is_equal_approx(1.0, 0.001)
	assert_bool(pool.is_exhausted()).is_false()


func test_spending_reduces_stamina() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	assert_bool(pool.try_spend(25.0)).is_true()
	assert_float(pool.get_current()).is_equal_approx(75.0, 0.001)


func test_spending_more_than_available_is_refused_entirely() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.try_spend(90.0)
	# A dodge either happens or it does not. It must never half happen.
	assert_bool(pool.try_spend(25.0)).is_false()
	assert_float(pool.get_current()).is_equal_approx(10.0, 0.001)


func test_regeneration_waits_for_the_delay() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.try_spend(50.0)

	# Inside the delay window nothing comes back.
	for i in 4:
		pool.tick(0.1)
	assert_float(pool.get_current()).is_equal_approx(50.0, 0.001)

	# The tick that crosses the delay also regenerates, for its whole step.
	pool.tick(0.1)
	assert_float(pool.get_current()).is_equal_approx(52.0, 0.001)

	# After that it regenerates at the profile rate of 20 per second.
	pool.tick(1.0)
	assert_float(pool.get_current()).is_equal_approx(72.0, 0.001)


func test_spending_again_restarts_the_delay() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.try_spend(50.0)
	pool.tick(0.4)
	pool.try_spend(10.0)
	# The second spend resets the timer, so this tick must not regenerate.
	pool.tick(0.4)
	assert_float(pool.get_current()).is_equal_approx(40.0, 0.001)


func test_regeneration_stops_at_capacity() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.try_spend(10.0)
	pool.tick(1.0)
	for i in 20:
		pool.tick(1.0)
	assert_float(pool.get_current()).is_equal_approx(100.0, 0.001)


func test_draining_to_zero_causes_exhaustion() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.drain(100.0)
	assert_bool(pool.is_exhausted()).is_true()
	assert_float(pool.get_current()).is_equal_approx(0.0, 0.001)


func test_drain_never_takes_more_than_remains() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	assert_float(pool.drain(30.0)).is_equal_approx(30.0, 0.001)
	assert_float(pool.drain(200.0)).is_equal_approx(70.0, 0.001)
	assert_float(pool.get_current()).is_equal_approx(0.0, 0.001)


func test_exhausted_pool_refuses_all_spending() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.drain(100.0)
	assert_bool(pool.try_spend(1.0)).is_false()
	assert_float(pool.drain(1.0)).is_equal_approx(0.0, 0.001)


func test_exhaustion_holds_until_the_recovery_threshold() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.drain(100.0)
	assert_bool(pool.is_exhausted()).is_true()

	# Recovery needs 25 of 100, and regeneration runs at 20 per second.
	# This tick crosses the delay and restores 10, which is not enough.
	pool.tick(0.5)
	assert_float(pool.get_current()).is_equal_approx(10.0, 0.001)
	assert_bool(pool.is_exhausted()).is_true()
	assert_bool(pool.try_spend(1.0)).is_false()

	# 20 restored, still short of the threshold.
	pool.tick(0.5)
	assert_float(pool.get_current()).is_equal_approx(20.0, 0.001)
	assert_bool(pool.is_exhausted()).is_true()

	# 30 restored, past the threshold, so spending unlocks.
	pool.tick(0.5)
	assert_float(pool.get_current()).is_equal_approx(30.0, 0.001)
	assert_bool(pool.is_exhausted()).is_false()
	assert_bool(pool.try_spend(1.0)).is_true()


func test_exhaustion_emits_signals_once() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	var exhausted_count: Array[int] = [0]
	var recovered_count: Array[int] = [0]
	pool.exhausted.connect(func() -> void: exhausted_count[0] += 1)
	pool.recovered.connect(func() -> void: recovered_count[0] += 1)

	pool.drain(100.0)
	pool.drain(50.0)
	assert_int(exhausted_count[0]).is_equal(1)

	pool.tick(0.5)
	for i in 30:
		pool.tick(0.1)
	assert_int(recovered_count[0]).is_equal(1)


func test_restore_bypasses_the_delay() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.try_spend(60.0)
	pool.restore(30.0)
	assert_float(pool.get_current()).is_equal_approx(70.0, 0.001)


func test_restore_can_clear_exhaustion() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.drain(100.0)
	pool.restore(40.0)
	assert_bool(pool.is_exhausted()).is_false()


func test_reset_refills_and_clears_exhaustion() -> void:
	var pool: StaminaPool = StaminaPool.new(_profile())
	pool.drain(100.0)
	pool.reset()
	assert_float(pool.get_current()).is_equal_approx(100.0, 0.001)
	assert_bool(pool.is_exhausted()).is_false()
	# A reset pool regenerates immediately rather than sitting in the delay.
	pool.try_spend(10.0)
	pool.tick(0.6)
	assert_float(pool.get_current()).is_greater(90.0)


func test_sprinting_drains_at_the_profile_rate() -> void:
	var profile: StaminaProfile = _profile()
	var pool: StaminaPool = StaminaPool.new(profile)
	# One second of sprinting at 10 per second.
	for i in 60:
		pool.drain(profile.sprint_cost_per_second * (1.0 / 60.0))
	assert_float(pool.get_current()).is_equal_approx(90.0, 0.1)
