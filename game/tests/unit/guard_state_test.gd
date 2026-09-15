extends GdUnitTestSuite
## Guards the parry timeline and what a guard does with an incoming blow.
##
## The owner specified these numbers precisely: a 0.30s window, a 0.20s gap
## after a miss where the guard is down, and a 1.20s cooldown before another
## window can be earned. Each is asserted against an explicit clock rather than
## by counting frames, so the timing is exact.


func _profile() -> BlockProfile:
	var profile: BlockProfile = BlockProfile.new()
	profile.parry_window = 0.30
	profile.parry_recovery = 0.20
	profile.parry_cooldown = 1.20
	profile.arc_degrees = 120.0
	profile.damage_reduction = 0.70
	profile.stamina_per_damage = 0.85
	profile.parry_stagger = 70.0
	profile.guard_break_stagger = 45.0
	return profile


func _packet(amount: float = 20.0) -> DamagePacket:
	var packet: DamagePacket = DamagePacket.new(amount, DamageType.Kind.SLASH, 10.0)
	# Attacker standing to the east, defender facing east: a frontal blow.
	packet.origin = Vector2(30.0, 0.0)
	return packet


# --- The parry timeline ----------------------------------------------------


func test_a_guard_that_is_not_raised_is_down() -> void:
	assert_int(GuardState.new(_profile()).phase_at(0.0)).is_equal(GuardState.Phase.DOWN)


func test_raising_guard_opens_a_parry_window() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(10.0)

	assert_int(guard.phase_at(10.0)).is_equal(GuardState.Phase.PARRY)
	assert_int(guard.phase_at(10.29)).is_equal(GuardState.Phase.PARRY)
	assert_bool(guard.can_parry_at(10.15)).is_true()


func test_the_parry_window_is_three_tenths_of_a_second() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)

	# Just inside, then just outside. A window a full second wide would make
	# parrying the default rather than a skill.
	assert_bool(guard.can_parry_at(0.299)).is_true()
	assert_bool(guard.can_parry_at(0.301)).is_false()


func test_missing_the_parry_leaves_the_guard_down_for_a_moment() -> void:
	# The punish. Reaching for a parry and missing is worse than simply holding.
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)

	assert_int(guard.phase_at(0.35)).is_equal(GuardState.Phase.RECOVERY)
	assert_int(guard.phase_at(0.49)).is_equal(GuardState.Phase.RECOVERY)
	assert_bool(guard.is_protecting_at(0.35)).is_false()


func test_the_guard_comes_up_after_the_recovery_gap() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)

	assert_int(guard.phase_at(0.51)).is_equal(GuardState.Phase.BLOCKING)
	assert_int(guard.phase_at(5.0)).is_equal(GuardState.Phase.BLOCKING)
	assert_bool(guard.is_protecting_at(0.51)).is_true()


func test_the_timeline_runs_parry_then_recovery_then_blocking_with_no_gaps() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)

	var seen: Array[int] = []
	var now: float = 0.0
	while now <= 1.0:
		var phase: int = guard.phase_at(now)
		if seen.is_empty() or seen[seen.size() - 1] != phase:
			seen.append(phase)
		now += 0.005

	assert_array(seen).is_equal(
		[GuardState.Phase.PARRY, GuardState.Phase.RECOVERY, GuardState.Phase.BLOCKING]
	)


# --- The anti-spam cooldown ------------------------------------------------


func test_re_raising_inside_the_cooldown_gives_no_parry_window() -> void:
	# Without this a player could mash guard and hold a parry window open
	# permanently, which would make the 0.30s window meaningless.
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)
	guard.lower_guard()
	guard.raise_guard(0.5)

	assert_bool(guard.can_parry_at(0.5)).is_false()
	assert_int(guard.phase_at(0.5)).is_equal(GuardState.Phase.BLOCKING)


func test_a_guard_raised_inside_the_cooldown_protects_immediately() -> void:
	# Mashing is not punished, it simply earns an ordinary block. There is no
	# recovery gap because no parry was attempted.
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)
	guard.lower_guard()
	guard.raise_guard(0.5)

	assert_bool(guard.is_protecting_at(0.5)).is_true()
	assert_bool(guard.is_protecting_at(0.7)).is_true()


func test_a_fresh_parry_window_is_earned_once_the_cooldown_elapses() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)
	guard.lower_guard()
	guard.raise_guard(1.25)

	assert_bool(guard.can_parry_at(1.25)).is_true()


func test_the_cooldown_is_reported_so_the_interface_can_show_it() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)

	assert_float(guard.parry_ready_in(0.0)).is_equal_approx(1.20, 0.001)
	assert_float(guard.parry_ready_in(0.6)).is_equal_approx(0.60, 0.001)
	assert_float(guard.parry_ready_in(2.0)).is_equal_approx(0.0, 0.001)


func test_holding_guard_does_not_restart_the_window() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)
	guard.raise_guard(0.1)

	assert_bool(guard.can_parry_at(0.35)).is_false()


func test_reset_clears_the_guard_and_the_cooldown() -> void:
	var guard: GuardState = GuardState.new(_profile())
	guard.raise_guard(0.0)
	guard.reset()

	assert_bool(guard.is_raised()).is_false()
	guard.raise_guard(0.1)
	assert_bool(guard.can_parry_at(0.1)).is_true()
