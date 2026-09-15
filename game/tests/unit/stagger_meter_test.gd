extends GdUnitTestSuite
## Guards accumulated impact and stagger, including the rule that an actor
## cannot be stun locked.


func _meter(threshold: float = 50.0) -> StaggerMeter:
	return StaggerMeter.new(threshold, 20.0, 0.5)


func test_a_new_meter_is_empty_and_steady() -> void:
	var meter: StaggerMeter = _meter()
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)
	assert_float(meter.get_ratio()).is_equal_approx(0.0, 0.001)
	assert_bool(meter.is_staggered()).is_false()


func test_impact_below_the_threshold_does_not_stagger() -> void:
	var meter: StaggerMeter = _meter()
	assert_bool(meter.accumulate(30.0)).is_false()
	assert_bool(meter.is_staggered()).is_false()
	assert_float(meter.get_ratio()).is_equal_approx(0.6, 0.001)


func test_enough_impact_staggers() -> void:
	var meter: StaggerMeter = _meter()
	meter.accumulate(30.0)
	assert_bool(meter.accumulate(25.0)).is_true()
	assert_bool(meter.is_staggered()).is_true()


func test_one_heavy_blow_can_stagger_outright() -> void:
	# A hammer should be able to open a target with a single swing.
	assert_bool(_meter().accumulate(80.0)).is_true()


func test_breaking_the_threshold_empties_the_meter() -> void:
	# Otherwise the next light tap would re-stagger immediately on recovery.
	var meter: StaggerMeter = _meter()
	meter.accumulate(60.0)
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)


func test_impact_decays_over_time() -> void:
	# Chip hits spread across a long fight must not add up to a stagger.
	var meter: StaggerMeter = _meter()
	meter.accumulate(40.0)

	meter.tick(1.0)
	assert_float(meter.get_current()).is_equal_approx(20.0, 0.001)

	meter.tick(1.0)
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)


func test_decay_never_goes_below_zero() -> void:
	var meter: StaggerMeter = _meter()
	meter.accumulate(10.0)
	meter.tick(100.0)
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)


func test_slow_chip_damage_never_staggers_but_quick_blows_do() -> void:
	var slow: StaggerMeter = _meter()
	for i in 6:
		slow.accumulate(15.0)
		slow.tick(1.0)
	assert_bool(slow.is_staggered()).is_false()

	var quick: StaggerMeter = _meter()
	for i in 6:
		quick.accumulate(15.0)
		quick.tick(0.05)
	assert_bool(quick.is_staggered()).is_true()


func test_stagger_wears_off() -> void:
	var meter: StaggerMeter = _meter()
	meter.accumulate(60.0)

	meter.tick(0.3)
	assert_bool(meter.is_staggered()).is_true()
	assert_float(meter.get_remaining()).is_equal_approx(0.2, 0.001)

	meter.tick(0.3)
	assert_bool(meter.is_staggered()).is_false()


func test_an_actor_cannot_be_stun_locked() -> void:
	# Impact is ignored while reeling. Without this, two attackers would pin a
	# target forever and being stun locked to death is not a fight.
	var meter: StaggerMeter = _meter()
	meter.accumulate(60.0)

	for i in 20:
		assert_bool(meter.accumulate(100.0)).is_false()

	meter.tick(0.6)
	assert_bool(meter.is_staggered()).is_false()


func test_a_target_can_be_staggered_again_after_recovering() -> void:
	# Not being stun lockable must not mean being immune afterwards.
	var meter: StaggerMeter = _meter()
	meter.accumulate(60.0)
	meter.tick(0.6)

	assert_bool(meter.accumulate(60.0)).is_true()


func test_signals_fire_once_each_way() -> void:
	var meter: StaggerMeter = _meter()
	var staggers: Array[int] = [0]
	var recoveries: Array[int] = [0]
	meter.staggered.connect(func() -> void: staggers[0] += 1)
	meter.recovered.connect(func() -> void: recoveries[0] += 1)

	meter.accumulate(60.0)
	meter.accumulate(60.0)
	assert_int(staggers[0]).is_equal(1)

	meter.tick(0.3)
	assert_int(recoveries[0]).is_equal(0)
	meter.tick(0.3)
	assert_int(recoveries[0]).is_equal(1)

	meter.tick(1.0)
	assert_int(recoveries[0]).is_equal(1)


func test_a_parry_can_stagger_by_rule_rather_than_arithmetic() -> void:
	# Parries and guard breaks stagger outright, whatever the meter holds.
	var meter: StaggerMeter = _meter()
	meter.force_stagger()

	assert_bool(meter.is_staggered()).is_true()
	assert_float(meter.get_remaining()).is_equal_approx(0.5, 0.001)


func test_a_forced_stagger_can_set_its_own_duration() -> void:
	var meter: StaggerMeter = _meter()
	meter.force_stagger(1.5)
	assert_float(meter.get_remaining()).is_equal_approx(1.5, 0.001)


func test_forcing_a_stagger_while_reeling_does_not_extend_it() -> void:
	var meter: StaggerMeter = _meter()
	meter.force_stagger(0.5)
	meter.tick(0.3)
	meter.force_stagger(5.0)
	assert_float(meter.get_remaining()).is_equal_approx(0.2, 0.001)


func test_zero_and_negative_impact_do_nothing() -> void:
	var meter: StaggerMeter = _meter()
	assert_bool(meter.accumulate(0.0)).is_false()
	assert_bool(meter.accumulate(-50.0)).is_false()
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)


func test_reset_clears_impact_and_stagger() -> void:
	var meter: StaggerMeter = _meter()
	meter.accumulate(60.0)
	meter.reset()

	assert_bool(meter.is_staggered()).is_false()
	assert_float(meter.get_current()).is_equal_approx(0.0, 0.001)


func test_stagger_resistance_is_applied_by_the_caller() -> void:
	# Resistances carry a stagger multiplier so a large creature shrugs off
	# blows that rock a lighter one. The meter itself stays unaware of it.
	var resist: Resistances = Resistances.new()
	resist.stagger = 0.4

	var hulk: StaggerMeter = _meter()
	assert_bool(hulk.accumulate(60.0 * resist.stagger)).is_false()

	var rattler: StaggerMeter = _meter()
	assert_bool(rattler.accumulate(60.0)).is_true()
