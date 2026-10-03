extends GdUnitTestSuite
## Poison: a dose taken a little at a time, added to by more, resisted by what a body is,
## and cleared by a draught.


func test_a_dose_is_taken_at_its_rate_until_it_is_spent() -> void:
	var meter: PoisonMeter = PoisonMeter.new()
	meter.add(9.0)
	assert_bool(meter.is_poisoned()).is_true()
	assert_float(meter.tick(1.0)).is_equal_approx(PoisonMeter.RATE, 0.0001)
	assert_float(meter.tick(10.0)).is_equal_approx(9.0 - PoisonMeter.RATE, 0.0001)
	assert_bool(meter.is_poisoned()).is_false()
	assert_float(meter.tick(1.0)).is_equal(0.0)


func test_a_second_dose_adds_to_the_first_and_a_cure_clears_both() -> void:
	var meter: PoisonMeter = PoisonMeter.new()
	var told: Array[bool] = []
	meter.changed.connect(func(poisoned: bool) -> void: told.append(poisoned))
	meter.add(4.0)
	meter.add(5.0)
	assert_float(meter.get_left()).is_equal(9.0)
	meter.cure()
	assert_bool(meter.is_poisoned()).is_false()
	# Told once going in and once coming out, however many doses.
	assert_array(told).is_equal([true, false])


func test_poison_is_its_own_kind_and_armour_can_resist_it() -> void:
	assert_str(DamageType.to_name(DamageType.Kind.POISON)).is_equal("poison")
	assert_bool(DamageType.all().has(DamageType.Kind.POISON)).is_true()
	var masked: Resistances = Resistances.from_reductions(0.0, 0.0, 0.0, 0.0, 1.0)
	assert_float(masked.multiplier_for(DamageType.Kind.POISON)).is_equal_approx(0.5, 0.0001)
	var bare: Resistances = Resistances.new()
	assert_float(Resistances.combine(bare, masked).poison).is_equal_approx(0.5, 0.0001)


func test_the_undead_do_not_sicken() -> void:
	for path in [
		"res://src/resources/combat/skeleton_resistances.tres",
		"res://src/resources/enemies/hulk_resistances.tres",
	]:
		var profile: Resistances = load(path)
		assert_float(profile.multiplier_for(DamageType.Kind.POISON)).is_equal(0.0)


func test_a_poisoned_bite_hurts_now_and_then_again_over_time() -> void:
	var combat: Combatant = auto_free(Combatant.new())
	add_child(combat)
	var bite: DamagePacket = DamagePacket.new(4.0, DamageType.Kind.PIERCE, 0.0)
	bite.poison = 6.0
	combat.receive(bite, Vector2.DOWN)
	var health: HealthPool = combat.get_health()
	assert_float(health.get_current()).is_equal_approx(health.get_capacity() - 4.0, 0.0001)
	assert_bool(combat.get_poison().is_poisoned()).is_true()
	await get_tree().create_timer(0.6).timeout
	assert_float(health.get_current()).is_less(health.get_capacity() - 4.5)


func test_a_body_that_takes_no_poison_is_not_poisoned_by_a_bite() -> void:
	var combat: Combatant = auto_free(Combatant.new())
	combat.resistances = load("res://src/resources/combat/skeleton_resistances.tres")
	add_child(combat)
	var bite: DamagePacket = DamagePacket.new(4.0, DamageType.Kind.PIERCE, 0.0)
	bite.poison = 6.0
	combat.receive(bite, Vector2.DOWN)
	assert_bool(combat.get_poison().is_poisoned()).is_false()
