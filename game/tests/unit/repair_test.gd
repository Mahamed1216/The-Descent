extends GdUnitTestSuite
## Paying to undo wear: the Phase 8 currency sink.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"


func _item(condition: float) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(SWORD))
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
