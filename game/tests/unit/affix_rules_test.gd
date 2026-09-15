extends GdUnitTestSuite
## Guards the validator the acceptance test depends on.
##
## `affix_roller_test.gd` asserts that no rolled combination is invalid. That
## proves nothing unless the validator can actually reject something, so every
## rule here is fed a hand-built combination that breaks it. A predicate stuck
## on `true` would pass the whole acceptance sweep and ship broken items.


func _affix(id: StringName, kind: int = AffixDefinition.Kind.PROPERTY) -> AffixDefinition:
	var affix: AffixDefinition = AffixDefinition.new()
	affix.id = id
	affix.kind = kind as AffixDefinition.Kind
	return affix


func _sword() -> ItemDefinition:
	var definition: ItemDefinition = WeaponItem.new()
	definition.id = &"test_sword"
	definition.slot = ItemSlot.Slot.WEAPON
	definition.family = &"sword"
	return definition


# --- The validator must be able to say no ----------------------------------


func test_the_validator_rejects_a_hand_built_conflicting_pair() -> void:
	# The test that stops the whole acceptance sweep being vacuous.
	var keen: AffixDefinition = _affix(&"keen")
	keen.tags = [&"sharp"]
	var serrated: AffixDefinition = _affix(&"serrated")
	serrated.excludes_tags = [&"sharp"]

	assert_bool(AffixRules.is_valid_combination([keen, serrated])).is_false()


func test_the_validator_rejects_a_hand_built_group_clash() -> void:
	var first: AffixDefinition = _affix(&"edge_one")
	first.group = &"edge"
	var second: AffixDefinition = _affix(&"edge_two")
	second.group = &"edge"

	assert_bool(AffixRules.is_valid_combination([first, second])).is_false()


func test_the_validator_accepts_a_legal_combination() -> void:
	var a: AffixDefinition = _affix(&"a")
	a.group = &"one"
	var b: AffixDefinition = _affix(&"b")
	b.group = &"two"

	assert_bool(AffixRules.is_valid_combination([a, b])).is_true()


func test_the_validator_finds_a_clash_anywhere_in_the_list() -> void:
	# Not only in the first pair, which a naive loop would miss.
	var filler_a: AffixDefinition = _affix(&"filler_a")
	var filler_b: AffixDefinition = _affix(&"filler_b")
	var keen: AffixDefinition = _affix(&"keen")
	keen.tags = [&"sharp"]
	var serrated: AffixDefinition = _affix(&"serrated")
	serrated.excludes_tags = [&"sharp"]

	assert_bool(AffixRules.is_valid_combination([filler_a, filler_b, keen, serrated])).is_false()


# --- Individual rules ------------------------------------------------------


func test_an_affix_never_conflicts_with_an_unrelated_one() -> void:
	assert_bool(AffixRules.conflicts(_affix(&"a"), _affix(&"b"))).is_false()


func test_an_affix_conflicts_with_itself() -> void:
	# The roller must not draw the same affix twice.
	var affix: AffixDefinition = _affix(&"same")
	assert_bool(AffixRules.conflicts(affix, affix)).is_true()
	assert_bool(AffixRules.conflicts(_affix(&"same"), _affix(&"same"))).is_true()


func test_an_empty_group_does_not_clash_with_another_empty_group() -> void:
	# Most affixes have no group; they must not all exclude each other.
	var a: AffixDefinition = _affix(&"a")
	var b: AffixDefinition = _affix(&"b")
	assert_str(str(a.group)).is_empty()
	assert_bool(AffixRules.conflicts(a, b)).is_false()


func test_a_null_affix_is_handled_rather_than_crashing() -> void:
	assert_bool(AffixRules.conflicts(null, _affix(&"a"))).is_false()
	assert_bool(AffixRules.may_appear_on(null, _sword(), ItemRarity.Tier.RARE)).is_false()
	assert_bool(AffixRules.may_appear_on(_affix(&"a"), null, ItemRarity.Tier.RARE)).is_false()


func test_rarity_gating() -> void:
	var legendary: AffixDefinition = _affix(&"legendary_only")
	legendary.min_rarity = ItemRarity.Tier.LEGENDARY

	assert_bool(AffixRules.may_appear_on(legendary, _sword(), ItemRarity.Tier.RARE)).is_false()
	assert_bool(AffixRules.may_appear_on(legendary, _sword(), ItemRarity.Tier.LEGENDARY)).is_true()
	assert_bool(AffixRules.may_appear_on(legendary, _sword(), ItemRarity.Tier.MYTHIC)).is_true()


func test_slot_and_family_gating() -> void:
	var head_only: AffixDefinition = _affix(&"visored")
	head_only.allowed_slots = [int(ItemSlot.Slot.HEAD)]
	assert_bool(AffixRules.may_appear_on(head_only, _sword(), ItemRarity.Tier.RARE)).is_false()

	var bladed: AffixDefinition = _affix(&"keen")
	bladed.allowed_families = [&"sword"]
	assert_bool(AffixRules.may_appear_on(bladed, _sword(), ItemRarity.Tier.RARE)).is_true()

	var hammer: ItemDefinition = _sword()
	hammer.family = &"hammer"
	assert_bool(AffixRules.may_appear_on(bladed, hammer, ItemRarity.Tier.RARE)).is_false()


func test_an_unrestricted_affix_fits_anywhere() -> void:
	var plain: AffixDefinition = _affix(&"plain")
	assert_bool(AffixRules.may_appear_on(plain, _sword(), ItemRarity.Tier.WORN)).is_true()

	var boots: ItemDefinition = ArmourItem.new()
	boots.id = &"boots"
	boots.slot = ItemSlot.Slot.FEET
	assert_bool(AffixRules.may_appear_on(plain, boots, ItemRarity.Tier.WORN)).is_true()


func test_counting_by_kind() -> void:
	var chosen: Array[AffixDefinition] = [
		_affix(&"a", AffixDefinition.Kind.STAT),
		_affix(&"b", AffixDefinition.Kind.STAT),
		_affix(&"c", AffixDefinition.Kind.PROPERTY),
		_affix(&"d", AffixDefinition.Kind.TRAIT),
	]
	assert_int(AffixRules.count_of_kind(chosen, AffixDefinition.Kind.STAT)).is_equal(2)
	assert_int(AffixRules.count_of_kind(chosen, AffixDefinition.Kind.PROPERTY)).is_equal(1)
	assert_int(AffixRules.count_of_kind(chosen, AffixDefinition.Kind.TRAIT)).is_equal(1)


# --- Whole-set reporting ---------------------------------------------------


func test_problems_are_reported_for_each_broken_rule() -> void:
	var band: RarityBand = RarityBand.new()
	band.rarity = ItemRarity.Tier.LEGENDARY
	band.affix_min = 1
	band.affix_max = 2
	band.stat_affix_cap = 1
	band.requires_trait = true

	var stats: Array[AffixDefinition] = [
		_affix(&"a", AffixDefinition.Kind.STAT),
		_affix(&"b", AffixDefinition.Kind.STAT),
	]
	var problems: String = "\n".join(
		AffixRules.describe_problems(stats, _sword(), ItemRarity.Tier.LEGENDARY, band)
	)

	assert_str(problems).contains("stat affixes exceeds the cap")
	assert_str(problems).contains("must carry a trait")


func test_a_sound_set_reports_nothing() -> void:
	var band: RarityBand = RarityBand.new()
	band.rarity = ItemRarity.Tier.RARE
	band.affix_min = 1
	band.affix_max = 3
	band.stat_affix_cap = 2
	band.requires_trait = false

	var chosen: Array[AffixDefinition] = [
		_affix(&"a", AffixDefinition.Kind.STAT),
		_affix(&"b", AffixDefinition.Kind.PROPERTY),
	]
	(
		assert_array(AffixRules.describe_problems(chosen, _sword(), ItemRarity.Tier.RARE, band))
		. is_empty()
	)


func test_a_malformed_affix_is_reported() -> void:
	var affix: AffixDefinition = _affix(&"contradictory")
	affix.tags = [&"loud"]
	affix.excludes_tags = [&"loud"]
	assert_str("\n".join(affix.describe_problems())).contains("excludes its own tag")

	var nameless: AffixDefinition = AffixDefinition.new()
	assert_str("\n".join(nameless.describe_problems())).contains("no id")
