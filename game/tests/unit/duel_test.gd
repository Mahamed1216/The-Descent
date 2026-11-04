extends GdUnitTestSuite
## The duel table (decision 0073): each side is a class in its kit as it is given, under the game's
## own rules for a guard, a ward, a parry, a bolt and armour; a duel is the same for the same seed;
## and no class beats every other, which is what the Phase 13 plan asks of the duel tests.

## Enough duels a pairing for the table to say something, few enough for the suite.
const DUELS: int = 12
const SEED: int = 1

var _roster: ClassRoster = null


func before() -> void:
	_roster = ClassRoster.shipped()


func _duelist(id: StringName, at: Vector2 = Vector2.ZERO) -> Duelist:
	return Duelist.of(_roster.find(id), at)


## A blow of [param attack] from [param from], as a swing or bolt would deliver it.
func _blow(attack: String, from: Vector2) -> DamagePacket:
	var definition: AttackDefinition = load("res://src/resources/combat/attacks/%s.tres" % attack)
	return definition.make_packet(from)


# --- A side is its class in its kit -------------------------------------------------------------


func test_each_side_is_its_class_in_the_kit_it_is_given() -> void:
	var knight: Duelist = _duelist(&"knight")
	assert_float(knight.health.get_capacity()).is_equal(_roster.find(&"knight").health)
	assert_object(knight.effects.shield).is_not_null()
	assert_str(String(knight.weapon().id)).is_equal("iron_sword")
	# Plate takes off half of a blade, or near enough.
	assert_float(knight.effects.resistances.multiplier_for(DamageType.Kind.SLASH)).is_less(0.6)
	var ranger: Duelist = _duelist(&"ranger")
	assert_int(ranger.arrows).is_equal(_roster.find(&"ranger").ammo_count)
	assert_bool(ranger.weapon().spends_ammo()).is_true()
	var mystic: Duelist = _duelist(&"mystic")
	assert_object(mystic.weapon()).is_instanceof(FocusItem)
	assert_int(mystic.mana_draughts).is_equal(2)
	assert_float(mystic.mana.get_capacity()).is_equal(_roster.find(&"mystic").mana)
	assert_int(DuelTactics.style_of(knight)).is_equal(DuelTactics.Style.SHIELD)
	assert_int(DuelTactics.style_of(ranger)).is_equal(DuelTactics.Style.ARCHER)
	assert_int(DuelTactics.style_of(mystic)).is_equal(DuelTactics.Style.CASTER)
	assert_int(DuelTactics.style_of(_duelist(&"assassin"))).is_equal(DuelTactics.Style.SKIRMISH)


func test_a_kit_is_given_as_the_kit_is_made_worn_and_of_middling_quality() -> void:
	# The weapon hits as hard as a kit piece does: its quality and wear, no better.
	var knight: Duelist = _duelist(&"knight")
	var made: ItemInstance = ItemInstance.new(knight.weapon())
	made.quality = ClassKit.QUALITY
	made.set_condition(ClassKit.CONDITION)
	assert_float(knight.effects.weapon_damage_scale).is_equal_approx(
		made.get_stats().damage_scale, 0.0001
	)


# --- The game's rules -------------------------------------------------------------------------


func test_a_raised_shield_takes_most_of_an_arrow_for_a_little_breath() -> void:
	var knight: Duelist = _duelist(&"knight", Vector2.ZERO)
	knight.facing = Vector2.RIGHT
	knight.guard.raise_guard(0.0)
	var breath: float = knight.stamina.get_current()
	var outcome: DefenceOutcome = knight.take(_blow("bow_full", Vector2(300, 0)), 1.0)
	assert_bool(outcome.is_defended()).is_true()
	assert_float(knight.health.get_current()).is_greater(knight.health.get_capacity() - 3.0)
	assert_float(knight.stamina.get_current()).is_less(breath)


func test_a_blow_from_behind_the_guard_is_not_blocked() -> void:
	var knight: Duelist = _duelist(&"knight", Vector2.ZERO)
	knight.facing = Vector2.RIGHT
	knight.guard.raise_guard(0.0)
	var outcome: DefenceOutcome = knight.take(_blow("dagger_light", Vector2(-40, 0)), 1.0)
	assert_bool(outcome.is_defended()).is_false()
	assert_float(knight.health.get_current()).is_less(knight.health.get_capacity())


func test_a_guard_raised_in_time_parries_and_the_striker_is_rocked() -> void:
	var assassin: Duelist = _duelist(&"assassin", Vector2.ZERO)
	assassin.facing = Vector2.RIGHT
	assassin.guard.raise_guard(1.0)
	var outcome: DefenceOutcome = assassin.take(_blow("sword_heavy", Vector2(60, 0)), 1.05)
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.PARRIED)
	assert_float(assassin.health.get_ratio()).is_equal(1.0)
	var knight: Duelist = _duelist(&"knight", Vector2(60, 0))
	knight.begin_swing(1.0)
	knight.rock(outcome.attacker_stagger)
	assert_bool(knight.stagger.is_staggered()).is_true()
	assert_object(knight.swing).is_null()


func test_a_ward_turns_what_it_holds_of_the_next_blow() -> void:
	var mystic: Duelist = _duelist(&"mystic")
	mystic.barrier.raise(30.0, 10.0)
	mystic.take(_blow("dagger_light", Vector2(40, 0)), 1.0)
	assert_float(mystic.health.get_ratio()).is_equal(1.0)
	assert_bool(mystic.barrier.get_amount() < 30.0).is_true()


func test_an_archer_without_arrows_cannot_loose_and_a_caster_pays_for_a_spell() -> void:
	var ranger: Duelist = _duelist(&"ranger")
	ranger.arrows = 0
	assert_bool(ranger.begin_swing(1.0)).is_false()
	var mystic: Duelist = _duelist(&"mystic")
	var spark: SpellDefinition = (mystic.weapon() as FocusItem).spells[0]
	var mana: float = mystic.mana.get_current()
	assert_bool(mystic.begin_cast(spark)).is_true()
	assert_float(mystic.mana.get_current()).is_equal_approx(mana - spark.mana, 0.001)


func test_a_draught_heals_once() -> void:
	var assassin: Duelist = _duelist(&"assassin")
	assassin.take(_blow("sword_heavy", Vector2(40, 0)), 1.0)
	var hurt: float = assassin.health.get_current()
	assert_bool(assassin.drink_healing()).is_true()
	assert_float(assassin.health.get_current()).is_greater(hurt)
	assert_bool(assassin.drink_healing()).is_false()


# --- A duel -----------------------------------------------------------------------------------


func test_a_duel_is_the_same_for_the_same_seed_and_ends() -> void:
	var first: Dictionary = (
		Duel.between(_roster.find(&"knight"), _roster.find(&"assassin"), 5).run()
	)
	var again: Dictionary = (
		Duel.between(_roster.find(&"knight"), _roster.find(&"assassin"), 5).run()
	)
	assert_dict(again).is_equal(first)
	assert_float(float(first["seconds"])).is_less_equal(Duel.LONGEST + Duel.TICK)


func test_no_class_beats_every_other() -> void:
	# The Phase 13 plan's test for 13e (decision 0073): a pairing may be lopsided, as one class
	# answering another is, but no class may win more than its share against all three others.
	var table: DuelTable = DuelTable.play(_roster, DUELS, SEED)
	(
		assert_array(table.dominant())
		. override_failure_message("dominant in the duel table:\n%s" % table.to_markdown())
		. is_empty()
	)
