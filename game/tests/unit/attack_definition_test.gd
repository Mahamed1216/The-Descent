extends GdUnitTestSuite
## Guards swing timing and the packets an attack produces.
##
## Split from hit_resolver_test.gd, which covers reach and arc geometry.


func _sword() -> AttackDefinition:
	var attack: AttackDefinition = AttackDefinition.new()
	attack.id = &"test_sword"
	attack.damage = 14.0
	attack.kind = DamageType.Kind.SLASH
	attack.stagger = 10.0
	attack.windup = 0.20
	attack.active = 0.10
	attack.recovery = 0.25
	attack.reach = 30.0
	attack.arc_degrees = 100.0
	attack.stamina_cost = 14.0
	return attack


func _spear() -> AttackDefinition:
	# Long and narrow: the design bible has polearms controlling corridors.
	var attack: AttackDefinition = _sword()
	attack.reach = 60.0
	attack.arc_degrees = 30.0
	return attack


# --- Swing timeline --------------------------------------------------------


func test_a_swing_runs_windup_then_active_then_recovery() -> void:
	# Probed just inside each phase rather than exactly on the boundaries.
	# windup + active is 0.30000000000000004 in binary floating point, so a
	# probe at exactly 0.30 is testing IEEE arithmetic rather than game logic,
	# and would report a different phase on a different platform.
	var attack: AttackDefinition = _sword()

	assert_int(attack.phase_at(0.0)).is_equal(AttackDefinition.Phase.WINDUP)
	assert_int(attack.phase_at(0.19)).is_equal(AttackDefinition.Phase.WINDUP)
	assert_int(attack.phase_at(0.21)).is_equal(AttackDefinition.Phase.ACTIVE)
	assert_int(attack.phase_at(0.29)).is_equal(AttackDefinition.Phase.ACTIVE)
	assert_int(attack.phase_at(0.31)).is_equal(AttackDefinition.Phase.RECOVERY)
	assert_int(attack.phase_at(0.54)).is_equal(AttackDefinition.Phase.RECOVERY)
	assert_int(attack.phase_at(0.56)).is_equal(AttackDefinition.Phase.DONE)


func test_the_phases_cover_the_whole_swing_with_no_gaps() -> void:
	# Stronger than probing boundaries: walk the entire swing in small steps and
	# assert the phase only ever moves forward and never skips one.
	var attack: AttackDefinition = _sword()
	var seen: Array[int] = []
	var elapsed: float = 0.0

	while elapsed <= attack.total_duration() + 0.05:
		var phase: int = attack.phase_at(elapsed)
		if seen.is_empty() or seen[seen.size() - 1] != phase:
			seen.append(phase)
		elapsed += 0.005

	(
		assert_array(seen)
		. is_equal(
			[
				AttackDefinition.Phase.WINDUP,
				AttackDefinition.Phase.ACTIVE,
				AttackDefinition.Phase.RECOVERY,
				AttackDefinition.Phase.DONE,
			]
		)
	)


func test_only_the_active_window_can_land() -> void:
	var attack: AttackDefinition = _sword()
	assert_bool(attack.is_active_at(0.10)).is_false()
	assert_bool(attack.is_active_at(0.25)).is_true()
	assert_bool(attack.is_active_at(0.40)).is_false()


func test_total_duration_is_the_sum_of_the_phases() -> void:
	assert_float(_sword().total_duration()).is_equal_approx(0.55, 0.001)


func test_the_windup_gives_the_player_time_to_read_the_blow() -> void:
	# The art direction calls this an anticipation frame. A swing with no windup
	# cannot be parried on reaction, so the tell must be real.
	assert_float(_sword().windup).is_greater(0.1)


# --- Packets ---------------------------------------------------------------


func test_an_attack_makes_a_packet_carrying_its_own_values() -> void:
	var attack: AttackDefinition = _sword()
	attack.parryable = false
	var packet: DamagePacket = attack.make_packet(Vector2(5.0, 6.0))

	assert_float(packet.amount).is_equal_approx(14.0, 0.001)
	assert_int(packet.kind).is_equal(DamageType.Kind.SLASH)
	assert_float(packet.stagger).is_equal_approx(10.0, 0.001)
	assert_vector(packet.origin).is_equal(Vector2(5.0, 6.0))
	assert_bool(packet.parryable).is_false()


func test_each_swing_makes_a_fresh_packet() -> void:
	var attack: AttackDefinition = _sword()
	var first: DamagePacket = attack.make_packet(Vector2.ZERO)
	first.amount = 999.0

	assert_float(attack.make_packet(Vector2.ZERO).amount).is_equal_approx(14.0, 0.001)
