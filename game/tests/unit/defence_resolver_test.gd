extends GdUnitTestSuite
## Guards what a raised guard does with an incoming blow: parry, block, guard
## break, or nothing at all when the blow comes from outside the arc.
##
## Split from guard_state_test.gd, which covers the parry timeline itself.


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


# --- Resolving a blow ------------------------------------------------------


func test_a_parry_deflects_and_staggers_the_attacker() -> void:
	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.PARRY, Vector2.RIGHT, Vector2.ZERO, _packet(), _profile(), 100.0
	)

	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.PARRIED)
	assert_float(outcome.damage_multiplier).is_equal_approx(0.0, 0.001)
	assert_float(outcome.stamina_cost).is_equal_approx(0.0, 0.001)
	assert_float(outcome.attacker_stagger).is_equal_approx(70.0, 0.001)
	assert_bool(outcome.is_defended()).is_true()


func test_a_mistimed_parry_is_punished() -> void:
	# The RECOVERY phase eats the blow in full. This is the whole reason a parry
	# is a gamble rather than a strictly better block.
	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.RECOVERY, Vector2.RIGHT, Vector2.ZERO, _packet(), _profile(), 100.0
	)

	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)
	assert_float(outcome.damage_multiplier).is_equal_approx(1.0, 0.001)
	assert_bool(outcome.is_defended()).is_false()


func test_a_block_absorbs_most_damage_for_stamina() -> void:
	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, _packet(20.0), _profile(), 100.0
	)

	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.BLOCKED)
	# 70 percent absorbed, so 30 percent gets through as chip damage.
	assert_float(outcome.damage_multiplier).is_equal_approx(0.30, 0.001)
	# 14 absorbed at 0.85 stamina per point.
	assert_float(outcome.stamina_cost).is_equal_approx(11.9, 0.01)


func test_blocking_without_the_stamina_to_hold_breaks_the_guard() -> void:
	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, _packet(40.0), _profile(), 5.0
	)

	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.GUARD_BROKEN)
	assert_float(outcome.damage_multiplier).is_equal_approx(1.0, 0.001)
	assert_float(outcome.defender_stagger).is_equal_approx(45.0, 0.001)
	assert_bool(outcome.is_defended()).is_false()


func test_a_blow_from_behind_is_never_blocked() -> void:
	# Guarding covers a direction, not a bubble. This is what makes flanking
	# and breaking line of sight worth doing.
	var packet: DamagePacket = _packet()
	packet.origin = Vector2(-30.0, 0.0)

	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, packet, _profile(), 100.0
	)
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)


func test_a_parry_does_not_work_from_behind_either() -> void:
	var packet: DamagePacket = _packet()
	packet.origin = Vector2(-30.0, 0.0)

	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.PARRY, Vector2.RIGHT, Vector2.ZERO, packet, _profile(), 100.0
	)
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)


func test_the_guard_arc_has_edges() -> void:
	var profile: BlockProfile = _profile()
	var inside: DamagePacket = _packet()
	inside.origin = Vector2.RIGHT.rotated(deg_to_rad(55.0)) * 30.0
	var outside: DamagePacket = _packet()
	outside.origin = Vector2.RIGHT.rotated(deg_to_rad(65.0)) * 30.0

	(
		assert_int(
			(
				DefenceResolver
				. resolve(
					GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, inside, profile, 100.0
				)
				. kind
			)
		)
		. is_equal(DefenceOutcome.Kind.BLOCKED)
	)
	(
		assert_int(
			(
				DefenceResolver
				. resolve(
					GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, outside, profile, 100.0
				)
				. kind
			)
		)
		. is_equal(DefenceOutcome.Kind.HIT)
	)


func test_a_guard_that_is_down_defends_nothing() -> void:
	(
		assert_int(
			(
				DefenceResolver
				. resolve(
					GuardState.Phase.DOWN, Vector2.RIGHT, Vector2.ZERO, _packet(), _profile(), 100.0
				)
				. kind
			)
		)
		. is_equal(DefenceOutcome.Kind.HIT)
	)


func test_an_unparryable_blow_can_still_be_blocked() -> void:
	# Elite slams are unparryable but not unblockable.
	var packet: DamagePacket = _packet()
	packet.parryable = false

	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.PARRY, Vector2.RIGHT, Vector2.ZERO, packet, _profile(), 100.0
	)
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.BLOCKED)


func test_an_unblockable_blow_goes_straight_through_a_raised_guard() -> void:
	var packet: DamagePacket = _packet()
	packet.blockable = false

	var outcome: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, packet, _profile(), 100.0
	)
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)


func test_a_guard_breaking_weapon_is_dearer_to_hold_against() -> void:
	# The axe family's identity. The design bible has axes break armour and
	# shields, and guard_break_scale was rolled onto every axe and then read by
	# nothing at all.
	var ordinary: DamagePacket = _packet()
	var axe: DamagePacket = _packet()
	axe.guard_break = 2.5

	var held: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, ordinary, _profile(), 100.0
	)
	var heavy: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, axe, _profile(), 100.0
	)

	assert_int(heavy.kind).is_equal(DefenceOutcome.Kind.BLOCKED)
	(
		assert_float(heavy.stamina_cost)
		. override_failure_message(
			"a guard breaking weapon cost no more stamina to block than any other"
		)
		. is_greater(held.stamina_cost)
	)


func test_a_guard_breaker_breaks_a_guard_that_would_have_held() -> void:
	var axe: DamagePacket = _packet()
	axe.guard_break = 8.0

	var thin: float = 12.0
	var ordinary: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, _packet(), _profile(), thin
	)
	var broken: DefenceOutcome = DefenceResolver.resolve(
		GuardState.Phase.BLOCKING, Vector2.RIGHT, Vector2.ZERO, axe, _profile(), thin
	)

	assert_int(ordinary.kind).is_equal(DefenceOutcome.Kind.BLOCKED)
	assert_int(broken.kind).is_equal(DefenceOutcome.Kind.GUARD_BROKEN)
