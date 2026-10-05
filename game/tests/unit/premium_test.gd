extends GdUnitTestSuite
## The premium acts (decision 0040): binding gear so a death sends it home broken, and dyes
## that change how gear looks and nothing else.

const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"


func _sword(rarity: int = ItemRarity.Tier.EPIC) -> ItemInstance:
	var item: ItemInstance = ItemInstance.new(load(SWORD))
	item.rarity = rarity
	return item


func _economy(balance: int) -> LocalEconomyProvider:
	var profile: PlayerProfile = PlayerProfile.new()
	profile.credit(balance)
	profile.opening_balance = balance
	return LocalEconomyProvider.new(profile)


func test_only_gear_that_is_not_bound_already_can_be_bound() -> void:
	assert_bool(Binding.can_bind(_sword())).is_true()
	assert_bool(Binding.can_bind(ItemInstance.new(load(DRAUGHT)))).is_false()
	var bound: ItemInstance = _sword()
	bound.bound = true
	assert_bool(Binding.can_bind(bound)).is_false()
	var issued: ItemInstance = _sword()
	issued.issued = true
	assert_bool(Binding.can_bind(issued)).is_false()


func test_binding_costs_more_for_rarer_gear_and_never_less_than_the_floor() -> void:
	assert_int(Binding.cost_of(_sword(ItemRarity.Tier.WORN))).is_equal(Binding.MINIMUM_COST)
	assert_int(Binding.cost_of(_sword(ItemRarity.Tier.LEGENDARY))).is_greater(
		Binding.cost_of(_sword(ItemRarity.Tier.RARE))
	)
	# Priced on the item whole, so a battered sword costs as much to bind as a new one.
	var battered: ItemInstance = _sword(ItemRarity.Tier.LEGENDARY)
	battered.set_condition(0.2)
	assert_int(Binding.cost_of(battered)).is_equal(
		Binding.cost_of(_sword(ItemRarity.Tier.LEGENDARY))
	)


func test_binding_charges_its_price_and_marks_the_item() -> void:
	var item: ItemInstance = _sword()
	var economy: LocalEconomyProvider = _economy(10000)
	var price: int = Binding.cost_of(item)
	var result: Binding.Result = await Binding.bind(item, economy, "bind:1")
	assert_bool(result.is_ok()).is_true()
	assert_bool(item.bound).is_true()
	assert_int(economy.get_balance()).is_equal(10000 - price)
	assert_str(economy.get_ledger().last().reason_id).is_equal("bind")


func test_binding_nothing_is_paid_for_when_it_cannot_be_afforded() -> void:
	var item: ItemInstance = _sword(ItemRarity.Tier.LEGENDARY)
	var result: Binding.Result = await Binding.bind(item, _economy(1), "bind:2")
	assert_bool(result.is_ok()).is_false()
	assert_bool(item.bound).is_false()


func test_a_death_sends_bound_gear_home_broken_and_takes_the_rest() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new(6, 6)
	var bound: ItemInstance = _sword()
	bound.bound = true
	var plain: ItemInstance = _sword()
	carried.bag.place_auto(bound)
	carried.bag.place_auto(plain)
	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)
	assert_bool(result.to_stash.has(bound)).is_true()
	assert_bool(result.returned_by_binding.has(bound)).is_true()
	assert_bool(result.lost.has(plain)).is_true()

	var profile: PlayerProfile = PlayerProfile.new()
	profile.settle("run-bound", result)
	assert_float(bound.condition).is_equal(0.0)
	assert_bool(bound.is_broken()).is_true()


func test_through_the_gate_bound_gear_comes_home_whole() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new(6, 6)
	var bound: ItemInstance = _sword()
	bound.bound = true
	bound.set_condition(0.8)
	carried.bag.place_auto(bound)
	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.EXTRACTED)
	assert_bool(result.returned_by_binding.is_empty()).is_true()
	PlayerProfile.new().settle("run-whole", result)
	assert_float(bound.condition).is_equal_approx(0.8, 0.0001)


func test_the_dye_book_is_sound_and_has_its_twelve_dyes() -> void:
	var book: DyeBook = DyeBook.load_default()
	assert_int(book.dyes.size()).is_equal(12)
	var problems: PackedStringArray = book.describe_problems()
	assert_array(Array(problems)).override_failure_message("\n".join(problems)).is_empty()


func test_a_dye_charges_its_price_colours_the_item_and_washes_out_for_nothing() -> void:
	var book: DyeBook = DyeBook.load_default()
	var crimson: DyeDefinition = book.find_dye(&"blood_crimson")
	var item: ItemInstance = _sword()
	var economy: LocalEconomyProvider = _economy(1000)
	var paid: EconomyResult = await DyeBook.apply(item, crimson, economy, "dye:1")
	assert_bool(paid.is_ok()).is_true()
	assert_str(String(item.dye)).is_equal("blood_crimson")
	assert_int(economy.get_balance()).is_equal(1000 - crimson.price)
	assert_object(DyeBook.tint_of(item)).is_equal(crimson.colour)

	var again: EconomyResult = await DyeBook.apply(item, crimson, economy, "dye:2")
	assert_bool(again.is_ok()).is_false()
	assert_int(economy.get_balance()).is_equal(1000 - crimson.price)

	assert_bool(DyeBook.wash(item)).is_true()
	assert_object(DyeBook.tint_of(item)).is_equal(Color.WHITE)
	assert_int(economy.get_balance()).is_equal(1000 - crimson.price)


func test_a_dye_changes_nothing_about_what_an_item_does() -> void:
	var plain: ItemInstance = _sword()
	var dyed: ItemInstance = _sword()
	dyed.dye = &"ember_gold"
	assert_float(dyed.get_stats().damage_scale).is_equal(plain.get_stats().damage_scale)
	assert_float(dyed.get_stats().weight).is_equal(plain.get_stats().weight)


func test_bound_and_dye_are_kept_in_a_save() -> void:
	var item: ItemInstance = _sword()
	item.bound = true
	item.dye = &"void_black"
	var restored: ItemInstance = ItemInstance.from_dictionary(item.to_dictionary(), load(CATALOGUE))
	assert_bool(restored.bound).is_true()
	assert_str(String(restored.dye)).is_equal("void_black")
	var old: Dictionary = item.to_dictionary()
	old.erase("bound")
	old.erase("dye")
	var older: ItemInstance = ItemInstance.from_dictionary(old, load(CATALOGUE))
	assert_bool(older.bound).is_false()
	assert_str(String(older.dye)).is_equal("")


func test_a_bound_item_says_so_and_a_dyed_one_names_its_dye() -> void:
	var item: ItemInstance = _sword()
	item.bound = true
	item.dye = &"crypt_blue"
	var text: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(item):
		text.append(line.text)
	var joined: String = "\n".join(text)
	assert_str(joined).contains("Bound to you")
	assert_str(joined).contains("Dyed Crypt Blue")
