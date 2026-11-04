extends GdUnitTestSuite
## Gold and the quartermaster, as rules: what drops, what comes home, what a death
## takes, and what buying and selling do. None of it ever touches the token.

const RATTLER_LOOT: String = "res://src/resources/items/loot/rattler_loot.tres"
const HULK_LOOT: String = "res://src/resources/items/loot/hulk_loot.tres"
const STOCK: String = "res://src/resources/store/quartermaster.tres"
const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const EYE: String = "res://src/resources/items/organs/eye_of_cthulhu.tres"
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const ROPE: String = "res://src/resources/items/supplies/climbing_rope.tres"
const KEY: String = "res://src/resources/items/supplies/skeleton_key.tres"


func _item(path: String) -> ItemInstance:
	return ItemInstance.new(load(path))


# --- Gold in loot ----------------------------------------------------------------


func test_a_sources_gold_is_the_same_every_time_it_is_asked() -> void:
	var table: LootTable = load(HULK_LOOT)
	var floor_rng: DeterministicRng = DeterministicRng.new(77)
	for source_id in 6:
		var first: int = LootRoller.gold_for_source(table, 2, source_id, floor_rng)
		var again: int = LootRoller.gold_for_source(table, 2, source_id, DeterministicRng.new(77))
		assert_int(again).is_equal(first)


func test_a_hulk_always_carries_gold_and_deeper_hulks_carry_more() -> void:
	var table: LootTable = load(HULK_LOOT)
	var shallow: int = 0
	var deep: int = 0
	for source_id in 40:
		var first: int = LootRoller.gold_for_source(table, 1, source_id, DeterministicRng.new(5))
		assert_int(first).is_greater(0)
		shallow += first
		deep += LootRoller.gold_for_source(table, 6, source_id, DeterministicRng.new(5))
	assert_int(deep).is_greater(shallow)


func test_a_table_with_no_gold_gives_none() -> void:
	var table: LootTable = LootTable.new()
	for seed_value in 20:
		assert_int(table.roll_gold(3, DeterministicRng.new(seed_value))).is_equal(0)


func test_gold_never_changes_what_items_a_source_held() -> void:
	# Gold draws from a stream of its own. Asking for it first must not move a roll.
	var table: LootTable = load(RATTLER_LOOT)
	var before: Array[ItemInstance] = LootRoller.roll_for_source(
		table, 1, 4, DeterministicRng.new(9)
	)
	LootRoller.gold_for_source(table, 1, 4, DeterministicRng.new(9))
	var after: Array[ItemInstance] = LootRoller.roll_for_source(
		table, 1, 4, DeterministicRng.new(9)
	)
	assert_int(after.size()).is_equal(before.size())
	for index in before.size():
		assert_str(after[index].get_display_name()).is_equal(before[index].get_display_name())


# --- Gold and the end of a run ----------------------------------------------------


func test_gold_comes_home_through_the_gate_and_a_death_takes_it() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.gold = 57

	var extracted: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)
	assert_int(extracted.gold_to_stash).is_equal(57)
	assert_int(extracted.gold_lost).is_equal(0)

	var died: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_int(died.gold_to_stash).is_equal(0)
	assert_int(died.gold_lost).is_equal(57)


func test_a_relic_that_saves_the_run_saves_its_gold() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.gold = 30
	carried.bag.place_auto(_item("res://src/resources/items/relics/pallid_seal.tres"))
	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_bool(result.protected_by_relic).is_true()
	assert_int(result.gold_to_stash).is_equal(30)


func test_a_settled_run_banks_its_gold_once() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.gold = 44
	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)
	profile.settle("run-1", result)
	profile.settle("run-1", result)
	assert_int(profile.gold).is_equal(44)
	# Gold is not the token: the coin balance did not move.
	assert_int(profile.balance).is_equal(0)


# --- The quartermaster -----------------------------------------------------------


func test_the_shelf_is_stocked_with_what_the_owner_asked_for() -> void:
	var stock: StoreStock = load(STOCK)
	assert_array(stock.describe_problems()).is_empty()
	var sold: Array[StringName] = []
	for offer in stock.offers:
		sold.append(offer.definition.id)
	# Arrows joined the owner's three for the Ranger's bow (decision 0070), and a mana draught for
	# the Mystic (decision 0071), each put to the owner with its price.
	assert_array(sold).contains_exactly_in_any_order(
		[&"healing_draught", &"skeleton_key", &"climbing_rope", &"arrows", &"mana_draught"]
	)


func test_buying_puts_one_in_the_stash_and_takes_the_gold() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit_gold(100)
	var offer: StoreOffer = (load(STOCK) as StoreStock).offers[0]
	assert_int(Store.buy(profile, offer)).is_equal(Store.Outcome.BOUGHT)
	assert_int(profile.gold).is_equal(100 - offer.price)
	assert_int(profile.stash.get_count()).is_equal(1)
	assert_int(profile.balance).is_equal(0)


func test_too_little_gold_buys_nothing() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit_gold(5)
	var offer: StoreOffer = (load(STOCK) as StoreStock).offers[0]
	assert_int(Store.buy(profile, offer)).is_equal(Store.Outcome.TOO_POOR)
	assert_int(profile.gold).is_equal(5)
	assert_int(profile.stash.get_count()).is_equal(0)


func test_a_full_stash_is_not_charged_for_something_with_nowhere_to_go() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit_gold(1000)
	while profile.stash.place_auto(_item(SKULL)) != InventoryGrid.NONE:
		pass
	var offer: StoreOffer = (load(STOCK) as StoreStock).offers[0]
	assert_int(Store.buy(profile, offer)).is_equal(Store.Outcome.NO_ROOM)
	assert_int(profile.gold).is_equal(1000)


func test_what_things_sell_for() -> void:
	var stock: StoreStock = load(STOCK)
	var skull: ItemInstance = _item(SKULL)
	assert_int(Store.sell_price(skull)).is_equal((load(SKULL) as TrophyItem).value)

	# A supply fetches a third of its shelf price, so buying and selling back never
	# makes gold.
	var rope: ItemInstance = _item(ROPE)
	assert_int(Store.sell_price(rope, stock)).is_less(stock.price_of(load(ROPE)))

	# Better gear fetches more.
	var worn: ItemInstance = _item(SWORD)
	worn.rarity = ItemRarity.Tier.COMMON
	var fine: ItemInstance = _item(SWORD)
	fine.rarity = ItemRarity.Tier.EPIC
	assert_int(Store.sell_price(fine)).is_greater(Store.sell_price(worn))


func test_the_quartermaster_refuses_organs_and_what_was_only_issued() -> void:
	assert_int(Store.sell_price(_item(EYE))).is_equal(0)
	var issued: ItemInstance = _item(DRAUGHT)
	issued.issued = true
	assert_int(Store.sell_price(issued, load(STOCK))).is_equal(0)


func test_selling_pays_gold_and_never_coin() -> void:
	var profile: PlayerProfile = PlayerProfile.new()
	var paid: int = Store.sell(profile, _item(SKULL))
	assert_int(paid).is_greater(0)
	assert_int(profile.gold).is_equal(paid)
	assert_int(profile.balance).is_equal(0)


# --- What the pack says about supplies -------------------------------------------


func _texts(path: String) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(_item(path)):
		texts.append(line.text)
	return texts


func test_a_key_and_a_rope_say_what_they_are_for() -> void:
	assert_array(_texts(KEY)).contains(["Opens any one locked door, then breaks"])
	var rope: RopeItem = load(ROPE)
	assert_array(_texts(ROPE)).contains(
		["Climb out from anywhere in %d seconds" % roundi(rope.climb_seconds)]
	)
	assert_array(_texts(ROPE)).contains(["A step or a blow brings you back down"])
