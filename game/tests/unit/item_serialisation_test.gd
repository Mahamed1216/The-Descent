extends GdUnitTestSuite
## Guards the boundary a save file crosses.
##
## Phase 6 is about to persist items, and a save file is data from outside the
## program. The acceptance criterion says invalid affix combinations cannot roll;
## loading is the other door into the same room, and it was wide open. Rarity was
## read straight through, and affixes were re-admitted by id with no rules
## applied at all.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: StringName = &"iron_sword"


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE)


func _saved(overrides: Dictionary = {}) -> Dictionary:
	var data: Dictionary = {
		"definition": String(SWORD),
		"rarity": ItemRarity.Tier.RARE,
		"quality": 0.5,
		"condition": 0.8,
		"affixes": [],
		"provenance": {},
	}
	for key: Variant in overrides:
		data[key] = overrides[key]
	return data


func _restore(overrides: Dictionary = {}) -> ItemInstance:
	return ItemInstance.from_dictionary(_saved(overrides), _catalogue())


## Every affix in the catalogue that could legally sit on the base item.
func _legal_affixes_for(item: ItemDefinition, rarity: int) -> Array[AffixDefinition]:
	var legal: Array[AffixDefinition] = []
	for affix in _catalogue().affixes:
		if AffixRules.may_appear_on(affix, item, rarity):
			legal.append(affix)
	return legal


# --- Round trip ---------------------------------------------------------------


func test_a_rolled_item_survives_a_round_trip() -> void:
	var original: ItemInstance = ItemFactory.roll(
		_catalogue().find_definition(SWORD),
		ItemRarity.Tier.RARE,
		3,
		_catalogue().affixes,
		load("res://src/resources/items/catacombs_rarity_table.tres"),
		DeterministicRng.new(77)
	)

	var restored: ItemInstance = ItemInstance.from_dictionary(
		original.to_dictionary(), _catalogue()
	)

	assert_object(restored).is_not_null()
	assert_int(restored.rarity).is_equal(original.rarity)
	assert_float(restored.quality).is_equal_approx(original.quality, 0.0001)
	assert_float(restored.condition).is_equal_approx(original.condition, 0.0001)
	(
		assert_int(restored.affixes.size())
		. override_failure_message("a legitimately rolled item lost affixes on the way back in")
		. is_equal(original.affixes.size())
	)


func test_an_item_whose_base_is_gone_loads_as_nothing() -> void:
	# Better than a half item: the definition is where weight, slot and grid size
	# come from, and an item without one is a hole in the bag.
	assert_object(_restore({"definition": "a_weapon_that_was_deleted"})).is_null()


# --- Tampering ----------------------------------------------------------------


func test_an_impossible_rarity_is_clamped_rather_than_believed() -> void:
	assert_int(_restore({"rarity": 9999}).rarity).is_equal(ItemRarity.Tier.NAMED_UNIQUE)
	assert_int(_restore({"rarity": -40}).rarity).is_equal(ItemRarity.Tier.WORN)


func test_quality_and_condition_cannot_be_pushed_past_their_limits() -> void:
	var cheated: ItemInstance = _restore({"quality": 50.0, "condition": 12.0})
	assert_float(cheated.quality).is_equal_approx(1.0, 0.0001)
	assert_float(cheated.condition).is_equal_approx(1.0, 0.0001)

	var negative: ItemInstance = _restore({"quality": -3.0, "condition": -3.0})
	assert_float(negative.quality).is_equal_approx(0.0, 0.0001)
	assert_float(negative.condition).is_equal_approx(0.0, 0.0001)


func test_an_invented_affix_is_dropped() -> void:
	var item: ItemInstance = _restore({"affixes": ["affix_that_does_not_exist"]})
	assert_array(item.affixes).is_empty()


func test_a_combination_the_roller_could_never_produce_is_refused() -> void:
	# The acceptance criterion, coming in through the other door. Two affixes
	# from one group cannot roll together, so they must not load together.
	var base: ItemDefinition = _catalogue().find_definition(SWORD)
	var legal: Array[AffixDefinition] = _legal_affixes_for(base, ItemRarity.Tier.RARE)

	var conflicting: Array[String] = []
	for index in legal.size():
		for other in range(index + 1, legal.size()):
			if AffixRules.conflicts(legal[index], legal[other]):
				conflicting = [String(legal[index].id), String(legal[other].id)]
				break
		if not conflicting.is_empty():
			break

	(
		assert_array(conflicting)
		. override_failure_message("no two catalogue affixes conflict, so this proves nothing")
		. is_not_empty()
	)

	var item: ItemInstance = _restore({"affixes": conflicting})
	(
		assert_int(item.affixes.size())
		. override_failure_message(
			"a save file loaded two affixes that could never have rolled together"
		)
		. is_equal(1)
	)
	assert_bool(AffixRules.is_valid_combination(item.affixes)).is_true()


func test_an_affix_above_the_items_rarity_is_refused_on_load() -> void:
	var base: ItemDefinition = _catalogue().find_definition(SWORD)
	var gated: AffixDefinition = null
	for affix in _catalogue().affixes:
		if int(affix.min_rarity) > int(ItemRarity.Tier.WORN):
			gated = affix
			break
	if gated == null:
		return

	var item: ItemInstance = _restore(
		{"rarity": ItemRarity.Tier.WORN, "affixes": [String(gated.id)]}
	)
	assert_bool(AffixRules.may_appear_on(gated, base, ItemRarity.Tier.WORN)).is_false()
	(
		assert_array(item.affixes)
		. override_failure_message("a worn item loaded an affix it is not allowed to carry")
		. is_empty()
	)


# --- Identity --------------------------------------------------------------


func test_two_identical_rolls_are_still_two_different_items() -> void:
	# The thing nothing could say before. Same base, same rarity, same rolls,
	# and they are not the same sword.
	var first: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	var second: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))

	assert_str(first.item_id).is_not_empty()
	assert_str(second.item_id).is_not_empty()
	assert_str(second.item_id).is_not_equal(first.item_id)


func test_an_item_keeps_its_identity_across_a_save() -> void:
	var original: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	var restored: ItemInstance = ItemInstance.from_dictionary(
		original.to_dictionary(), _catalogue()
	)
	assert_str(restored.item_id).is_equal(original.item_id)


func test_an_item_saved_before_identity_existed_is_given_one() -> void:
	# A v3 save has no id and none can be invented that means anything, so the
	# item is minted a fresh one as it loads rather than coming back unable to
	# say which item it is.
	var restored: ItemInstance = ItemInstance.from_dictionary(_saved(), _catalogue())
	assert_str(restored.item_id).is_not_empty()


func test_a_minted_identity_is_never_reused() -> void:
	var seen: Dictionary = {}
	for index in 500:
		var id: String = ItemInstance.mint_id()
		assert_bool(seen.has(id)).override_failure_message("minted %s twice" % id).is_false()
		seen[id] = true


# --- Re-rolls --------------------------------------------------------------


func test_an_item_starts_with_every_re_roll_it_will_ever_have() -> void:
	var item: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	assert_int(item.reroll_count).is_equal(0)
	assert_int(Reroll.remaining(item)).is_equal(Reroll.MAX_REROLLS)
	assert_bool(Reroll.can_reroll(item)).is_true()


func test_the_cap_is_two_and_a_third_is_not_for_sale() -> void:
	# The load-bearing anti pay-to-win rule. With a hard-capped currency that
	# players buy rather than earn, an uncapped re-roll is the short path from
	# buying tokens to owning the best sword in the game.
	assert_int(Reroll.MAX_REROLLS).is_equal(2)

	var item: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	item.reroll_count = 2
	assert_int(Reroll.remaining(item)).is_equal(0)
	assert_bool(Reroll.can_reroll(item)).is_false()


func test_the_count_survives_a_save() -> void:
	var original: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	original.reroll_count = 1

	var restored: ItemInstance = ItemInstance.from_dictionary(
		original.to_dictionary(), _catalogue()
	)
	assert_int(restored.reroll_count).is_equal(1)
	assert_int(Reroll.remaining(restored)).is_equal(1)


func test_an_item_saved_before_re_rolls_existed_has_spent_none() -> void:
	var restored: ItemInstance = ItemInstance.from_dictionary(_saved(), _catalogue())
	assert_int(restored.reroll_count).is_equal(0)


func test_a_file_cannot_claim_back_a_re_roll_it_spent() -> void:
	# The save is a text file on the player's disk, so the clamp goes both ways:
	# a negative count would hand back a spent re-roll, and a count past the cap
	# would be a number the rule never produced.
	var spent: ItemInstance = ItemInstance.from_dictionary(
		_saved({"reroll_count": -5}), _catalogue()
	)
	assert_int(spent.reroll_count).is_equal(0)

	var impossible: ItemInstance = ItemInstance.from_dictionary(
		_saved({"reroll_count": 99}), _catalogue()
	)
	assert_int(impossible.reroll_count).is_equal(Reroll.MAX_REROLLS)
	assert_bool(Reroll.can_reroll(impossible)).is_false()


func test_nothing_has_a_re_roll_left_when_there_is_no_item() -> void:
	assert_int(Reroll.remaining(null)).is_equal(0)
	assert_bool(Reroll.can_reroll(null)).is_false()
