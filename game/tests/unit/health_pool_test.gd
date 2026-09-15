extends GdUnitTestSuite
## Guards hit points, resistance arithmetic and death.


func _skeleton() -> Resistances:
	# The shipped catacomb profile: an arrow passes between ribs, a hammer
	# shatters them.
	var resist: Resistances = Resistances.new()
	resist.slash = 1.0
	resist.pierce = 0.5
	resist.blunt = 1.5
	return resist


func _packet(amount: float, kind: int = DamageType.Kind.SLASH) -> DamagePacket:
	return DamagePacket.new(amount, kind, 0.0)


func test_a_new_pool_is_full_and_alive() -> void:
	var health: HealthPool = HealthPool.new(80.0)
	assert_float(health.get_current()).is_equal_approx(80.0, 0.001)
	assert_float(health.get_ratio()).is_equal_approx(1.0, 0.001)
	assert_bool(health.is_dead()).is_false()


func test_damage_reduces_health() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	var result: DamageResult = health.apply(_packet(30.0))

	assert_float(result.dealt).is_equal_approx(30.0, 0.001)
	assert_float(health.get_current()).is_equal_approx(70.0, 0.001)
	assert_bool(result.killed).is_false()


func test_blunt_beats_pierce_against_a_skeleton() -> void:
	# The design bible rule, as arithmetic: hammers punish skeletons and arrows
	# pass through them.
	var resist: Resistances = _skeleton()

	var by_hammer: HealthPool = HealthPool.new(100.0)
	var blunt: DamageResult = by_hammer.apply(_packet(20.0, DamageType.Kind.BLUNT), resist)

	var by_arrow: HealthPool = HealthPool.new(100.0)
	var pierce: DamageResult = by_arrow.apply(_packet(20.0, DamageType.Kind.PIERCE), resist)

	assert_float(blunt.dealt).is_equal_approx(30.0, 0.001)
	assert_float(pierce.dealt).is_equal_approx(10.0, 0.001)
	assert_float(blunt.dealt).is_greater(pierce.dealt)


func test_a_result_reports_resistance_and_weakness() -> void:
	var resist: Resistances = _skeleton()
	var health: HealthPool = HealthPool.new(200.0)

	assert_bool(health.apply(_packet(10.0, DamageType.Kind.PIERCE), resist).resisted).is_true()
	assert_bool(health.apply(_packet(10.0, DamageType.Kind.BLUNT), resist).amplified).is_true()
	assert_bool(health.apply(_packet(10.0, DamageType.Kind.SLASH), resist).resisted).is_false()


func test_resistance_queries_match_the_multipliers() -> void:
	var resist: Resistances = _skeleton()
	assert_bool(resist.resists(DamageType.Kind.PIERCE)).is_true()
	assert_bool(resist.is_weak_to(DamageType.Kind.BLUNT)).is_true()
	assert_bool(resist.resists(DamageType.Kind.SLASH)).is_false()
	assert_bool(resist.is_weak_to(DamageType.Kind.SLASH)).is_false()


func test_no_resistance_profile_means_full_damage() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	assert_float(health.apply(_packet(25.0, DamageType.Kind.BLUNT)).dealt).is_equal_approx(
		25.0, 0.001
	)


func test_lethal_damage_kills_and_reports_overkill() -> void:
	var health: HealthPool = HealthPool.new(20.0)
	var result: DamageResult = health.apply(_packet(50.0))

	assert_bool(result.killed).is_true()
	assert_float(result.overkill).is_equal_approx(30.0, 0.001)
	assert_float(health.get_current()).is_equal_approx(0.0, 0.001)
	assert_bool(health.is_dead()).is_true()


func test_exactly_lethal_damage_kills() -> void:
	var health: HealthPool = HealthPool.new(20.0)
	var result: DamageResult = health.apply(_packet(20.0))
	assert_bool(result.killed).is_true()
	assert_float(result.overkill).is_equal_approx(0.0, 0.001)


func test_a_corpse_cannot_be_killed_twice() -> void:
	# Two blows landing on the same frame must not emit death twice, or every
	# listener from loot to audio fires again.
	var health: HealthPool = HealthPool.new(10.0)
	var deaths: Array[int] = [0]
	health.died.connect(func() -> void: deaths[0] += 1)

	health.apply(_packet(50.0))
	var second: DamageResult = health.apply(_packet(50.0))

	assert_int(deaths[0]).is_equal(1)
	assert_bool(second.killed).is_false()
	assert_float(second.dealt).is_equal_approx(0.0, 0.001)


func test_the_damaged_signal_carries_the_result() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	var seen: Array[DamageResult] = []
	health.damaged.connect(func(result: DamageResult) -> void: seen.append(result))

	health.apply(_packet(12.0, DamageType.Kind.BLUNT))

	assert_int(seen.size()).is_equal(1)
	assert_float(seen[0].dealt).is_equal_approx(12.0, 0.001)
	assert_int(seen[0].kind).is_equal(DamageType.Kind.BLUNT)


func test_zero_and_negative_damage_do_nothing() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	var hits: Array[int] = [0]
	health.damaged.connect(func(_result: DamageResult) -> void: hits[0] += 1)

	health.apply(_packet(0.0))
	health.apply(_packet(-40.0))

	assert_float(health.get_current()).is_equal_approx(100.0, 0.001)
	assert_int(hits[0]).is_equal(0)


func test_healing_restores_but_never_past_capacity() -> void:
	var health: HealthPool = HealthPool.new(100.0)
	health.apply(_packet(60.0))

	assert_float(health.heal(20.0)).is_equal_approx(20.0, 0.001)
	assert_float(health.get_current()).is_equal_approx(60.0, 0.001)

	assert_float(health.heal(500.0)).is_equal_approx(40.0, 0.001)
	assert_float(health.get_current()).is_equal_approx(100.0, 0.001)


func test_healing_cannot_raise_the_dead() -> void:
	# Coming back from the dead is a gameplay event with its own rules, not
	# something a late landing heal should cause by accident.
	var health: HealthPool = HealthPool.new(10.0)
	health.apply(_packet(50.0))

	assert_float(health.heal(100.0)).is_equal_approx(0.0, 0.001)
	assert_bool(health.is_dead()).is_true()


func test_reset_restores_the_pool_and_clears_death() -> void:
	var health: HealthPool = HealthPool.new(50.0)
	health.apply(_packet(999.0))
	health.reset()

	assert_bool(health.is_dead()).is_false()
	assert_float(health.get_current()).is_equal_approx(50.0, 0.001)


func test_a_packet_duplicates_without_sharing_state() -> void:
	# Attack definitions hand out packets repeatedly; a caller mutating one must
	# not alter the next swing.
	var original: DamagePacket = DamagePacket.new(10.0, DamageType.Kind.BLUNT, 5.0)
	original.origin = Vector2(3.0, 4.0)
	original.parryable = false

	var copy: DamagePacket = original.duplicate_packet()
	copy.amount = 99.0

	assert_float(original.amount).is_equal_approx(10.0, 0.001)
	assert_int(copy.kind).is_equal(DamageType.Kind.BLUNT)
	assert_float(copy.stagger).is_equal_approx(5.0, 0.001)
	assert_vector(copy.origin).is_equal(Vector2(3.0, 4.0))
	assert_bool(copy.parryable).is_false()


func test_damage_kind_names() -> void:
	assert_str(DamageType.to_name(DamageType.Kind.SLASH)).is_equal("slash")
	assert_str(DamageType.to_name(DamageType.Kind.BLUNT)).is_equal("blunt")
	assert_str(DamageType.to_name(99)).is_equal("unknown")
	assert_int(DamageType.all().size()).is_equal(3)
