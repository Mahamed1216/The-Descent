extends GdUnitTestSuite
## Paying to undo wear: the Phase 8 currency sink.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"


## An Epic sword: the coin repair is the high-tier one, for Epic and above (decision 0040).
func _item(condition: float, rarity: int = ItemRarity.Tier.EPIC) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(SWORD))
	item.rarity = rarity
	item.set_condition(condition)
	return item


func _economy(balance: int) -> LocalEconomyProvider:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit(balance)
	profile.opening_balance = balance
	return LocalEconomyProvider.new(profile)


func test_a_nearly_pristine_item_is_not_worth_mending() -> void:
	# Charging for rounding a number is a tax, not a decision.
	assert_bool(Repair.can_repair(_item(1.0))).is_false()
	assert_bool(Repair.can_repair(_item(0.95))).is_false()
	assert_int(Repair.cost_of(_item(0.95))).is_equal(0)


func test_a_worn_item_can_be_mended_and_costs_something() -> void:
	var item: ItemInstance = _item(0.4)
	assert_bool(Repair.can_repair(item)).is_true()
	assert_int(Repair.cost_of(item)).is_greater_equal(Repair.MINIMUM_COST)


func test_the_more_worn_it_is_the_more_it_costs() -> void:
	assert_int(Repair.cost_of(_item(0.2))).is_greater(Repair.cost_of(_item(0.7)))


func test_mending_restores_the_item_in_place() -> void:
	# In place, so the sword a player has been carrying is still that sword.
	var item: ItemInstance = _item(0.3)
	var economy: LocalEconomyProvider = _economy(1000)
	var result: Repair.Result = await Repair.repair(item, economy, "mend:1")

	assert_bool(result.is_ok()).is_true()
	assert_object(result.repaired).is_same(item)
	assert_float(item.condition).is_equal_approx(1.0, 0.0001)
	assert_int(result.spent).is_greater(0)


func test_mending_cannot_make_an_item_better_than_new() -> void:
	var item: ItemInstance = _item(0.3)
	var economy: LocalEconomyProvider = _economy(1000)
	await Repair.repair(item, economy, "mend:1")
	assert_float(item.condition).is_less_equal(1.0)


func test_nothing_is_spent_when_the_player_cannot_afford_it() -> void:
	var item: ItemInstance = _item(0.2)
	var economy: LocalEconomyProvider = _economy(1)
	var result: Repair.Result = await Repair.repair(item, economy, "mend:1")

	assert_bool(result.is_ok()).is_false()
	assert_int(result.reason).is_equal(EconomyResult.Reason.INSUFFICIENT_FUNDS)
	assert_float(item.condition).is_equal_approx(0.2, 0.0001)
	assert_int(economy.get_balance()).is_equal(1)


func test_mending_the_same_request_twice_charges_once() -> void:
	# The duplicate request case, through the sink rather than through the
	# ledger directly: a held key or a double click must not charge twice.
	var item: ItemInstance = _item(0.3)
	var economy: LocalEconomyProvider = _economy(1000)

	var first: Repair.Result = await Repair.repair(item, economy, "mend:1")
	var after_first: int = economy.get_balance()
	item.set_condition(0.3)
	var second: Repair.Result = await Repair.repair(item, economy, "mend:1")

	assert_bool(first.is_ok()).is_true()
	assert_bool(second.is_ok()).is_false()
	assert_int(second.reason).is_equal(EconomyResult.Reason.ALREADY_APPLIED)
	assert_int(economy.get_balance()).is_equal(after_first)


func test_mending_writes_one_entry_and_the_books_still_balance() -> void:
	var item: ItemInstance = _item(0.3)
	var economy: LocalEconomyProvider = _economy(1000)
	await Repair.repair(item, economy, "mend:1")

	assert_int(economy.get_ledger().size()).is_equal(1)
	assert_str(economy.get_ledger().last().reason_id).is_equal("repair")
	assert_bool(economy.is_consistent()).is_true()


func test_a_repair_with_no_economy_behind_it_changes_nothing() -> void:
	var item: ItemInstance = _item(0.3)
	var result: Repair.Result = await Repair.repair(item, null, "mend:1")
	assert_bool(result.is_ok()).is_false()
	assert_float(item.condition).is_equal_approx(0.3, 0.0001)


func test_coin_buys_only_the_high_tier_repair() -> void:
	var rare: ItemInstance = _item(0.3, ItemRarity.Tier.RARE)
	var economy: LocalEconomyProvider = _economy(1000)
	var result: Repair.Result = await Repair.repair(rare, economy, "mend:rare")
	assert_bool(result.is_ok()).is_false()
	assert_int(result.reason).is_equal(EconomyResult.Reason.REFUSED)
	assert_int(economy.get_balance()).is_equal(1000)
	assert_bool(Repair.is_high_tier(_item(0.3, ItemRarity.Tier.EPIC))).is_true()
	assert_bool(Repair.is_high_tier(rare)).is_false()


func test_gold_mends_anything_below_epic_at_the_coin_price() -> void:
	var rare: ItemInstance = _item(0.3, ItemRarity.Tier.RARE)
	var profile: PlayerProfile = PlayerProfile.new()
	profile.gold = 500
	var price: int = Repair.cost_of(rare)
	var result: Repair.Result = Repair.repair_for_gold(rare, profile)
	assert_bool(result.is_ok()).is_true()
	assert_int(profile.gold).is_equal(500 - price)
	assert_float(rare.condition).is_equal_approx(1.0, 0.0001)


func test_gold_will_not_mend_epic_and_above_or_what_it_cannot_afford() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.gold = 1
	var epic: Repair.Result = Repair.repair_for_gold(_item(0.3), profile)
	assert_int(epic.reason).is_equal(EconomyResult.Reason.REFUSED)
	var rare: ItemInstance = _item(0.1, ItemRarity.Tier.RARE)
	var poor: Repair.Result = Repair.repair_for_gold(rare, profile)
	assert_int(poor.reason).is_equal(EconomyResult.Reason.INSUFFICIENT_FUNDS)
	assert_float(rare.condition).is_equal_approx(0.1, 0.0001)
	assert_int(profile.gold).is_equal(1)
