extends GdUnitTestSuite
## What a re-roll is and costs, beyond the cap the serialisation tests hold (decision 0045): gear
## only, never a thing that is not worn or a named unique; the first costs 0.6 of the item's value
## and the second 1.4; a re-roll draws affixes and quality again and keeps everything else; and
## the server's answer is what an online re-roll takes.

const SWORD: StringName = &"iron_sword"
const SKULL: StringName = &"rattler_skull"
const UNIQUE: StringName = &"oathbreaker"
const SINKS_SOURCE: String = "res://../services/game-api/src/economy/sinks.ts"


func _catalogue() -> ItemCatalogue:
	return Profile.get_catalogue()


func _table() -> RarityTable:
	return _catalogue().library.rules.rarity_table


func _item(id: StringName, rarity: int = ItemRarity.Tier.RARE) -> ItemInstance:
	var definition: ItemDefinition = _catalogue().find_definition(id)
	return ItemFactory.roll(
		definition, rarity, 6, _catalogue().affixes, _table(), DeterministicRng.new(17)
	)


func test_re_rolls_gear_and_nothing_else() -> void:
	assert_bool(Reroll.is_rerollable(_item(SWORD))).is_true()
	assert_bool(Reroll.is_rerollable(_item(SKULL))).is_false()
	assert_bool(Reroll.is_rerollable(_item(UNIQUE))).is_false()
	assert_bool(Reroll.is_rerollable(null)).is_false()
	assert_bool(Reroll.can_reroll(_item(SKULL))).is_false()
	assert_int(Reroll.price(_item(UNIQUE))).is_equal(0)


func test_the_second_re_roll_costs_more_than_the_first() -> void:
	var sword: ItemInstance = _item(SWORD)
	var value: int = ItemValue.market_value(sword)
	assert_int(Reroll.price(sword)).is_equal(maxi(1, roundi(value * 0.6)))
	sword.reroll_count = 1
	assert_int(Reroll.price(sword)).is_equal(maxi(1, roundi(value * 1.4)))
	sword.reroll_count = 2
	assert_int(Reroll.price(sword)).is_equal(0)


func test_prices_an_item_as_the_server_does() -> void:
	# The server's own reference: a Rare at an average roll and whole is worth 90. The two prices
	# agreeing is what makes the price the bench shows the price the server charges.
	var sword: ItemInstance = ItemInstance.new(_catalogue().find_definition(SWORD))
	sword.rarity = ItemRarity.Tier.RARE
	sword.quality = 0.5
	sword.condition = 1.0
	assert_int(ItemValue.market_value(sword)).is_equal(90)
	assert_int(Reroll.price(sword)).is_equal(54)


func test_a_re_roll_draws_affixes_and_quality_again_and_keeps_the_rest() -> void:
	var sword: ItemInstance = _item(SWORD, ItemRarity.Tier.EPIC)
	var id: String = sword.item_id
	var condition: float = sword.condition
	(
		assert_bool(
			Reroll.apply_local(sword, _table(), _catalogue().affixes, DeterministicRng.new(3))
		)
		. is_true()
	)
	assert_int(sword.reroll_count).is_equal(1)
	assert_int(sword.rarity).is_equal(ItemRarity.Tier.EPIC)
	assert_str(sword.item_id).is_equal(id)
	assert_float(sword.condition).is_equal(condition)
	assert_array(Array(ItemFactory.describe_problems(sword, _table()))).is_empty()


func test_the_same_seed_draws_the_same_re_roll() -> void:
	var first: ItemInstance = _item(SWORD, ItemRarity.Tier.LEGENDARY)
	var second: ItemInstance = _item(SWORD, ItemRarity.Tier.LEGENDARY)
	Reroll.apply_local(first, _table(), _catalogue().affixes, DeterministicRng.new(99))
	Reroll.apply_local(second, _table(), _catalogue().affixes, DeterministicRng.new(99))
	assert_float(first.quality).is_equal(second.quality)
	assert_array(first.affixes).is_equal(second.affixes)


func test_a_third_re_roll_and_a_re_roll_of_a_skull_change_nothing() -> void:
	var sword: ItemInstance = _item(SWORD)
	sword.reroll_count = Reroll.MAX_REROLLS
	var quality: float = sword.quality
	(
		assert_bool(
			Reroll.apply_local(sword, _table(), _catalogue().affixes, DeterministicRng.new(1))
		)
		. is_false()
	)
	assert_float(sword.quality).is_equal(quality)
	var skull: ItemInstance = _item(SKULL)
	(
		assert_bool(
			Reroll.apply_local(skull, _table(), _catalogue().affixes, DeterministicRng.new(1))
		)
		. is_false()
	)
	assert_int(skull.reroll_count).is_equal(0)


func test_takes_what_the_server_drew() -> void:
	var held: ItemInstance = _item(SWORD)
	var answered: ItemInstance = _item(SWORD)
	Reroll.apply_local(answered, _table(), _catalogue().affixes, DeterministicRng.new(5))
	Reroll.take(held, answered)
	assert_float(held.quality).is_equal(answered.quality)
	assert_array(held.affixes).is_equal(answered.affixes)
	assert_int(held.reroll_count).is_equal(1)


## Read from the service, so the cap or a price changed there without here fails.
func test_the_cap_and_the_prices_are_the_services_own() -> void:
	var source: String = FileAccess.get_file_as_string(ProjectSettings.globalize_path(SINKS_SOURCE))
	assert_str(source).is_not_empty()
	var cap: RegExMatch = RegEx.create_from_string("export const MAX_REROLLS = ([0-9]+);").search(
		source
	)
	assert_int(cap.get_string(1).to_int()).is_equal(Reroll.MAX_REROLLS)
	var fractions: RegExMatch = (
		RegEx.create_from_string("export const REROLL_FRACTIONS = \\[([0-9., ]+)\\]").search(source)
	)
	var read: Array[float] = []
	for part in fractions.get_string(1).split(","):
		read.append(part.strip_edges().to_float())
	assert_array(read).is_equal(Reroll.FRACTIONS)
