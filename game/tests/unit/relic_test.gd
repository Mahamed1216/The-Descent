extends GdUnitTestSuite
## Guards the authored protection relic.
##
## The rules live in [RunSettlement] and are tested there. This is about the item
## that actually ships: that it exists, that it is rare enough to be a story
## rather than a drop rate, that its charges survive a save, and that a player
## can see how many are left before deciding to descend.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const HULK_LOOT: String = "res://src/resources/items/loot/hulk_loot.tres"
const RATTLER_LOOT: String = "res://src/resources/items/loot/rattler_loot.tres"
const SEAL: StringName = &"pallid_seal"


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE)


func _seal() -> ItemInstance:
	return ItemInstance.new(_catalogue().find_definition(SEAL))


func _weight_of(table: LootTable, id: StringName) -> float:
	for entry in table.entries:
		if entry != null and entry.definition != null and entry.definition.id == id:
			return entry.weight
	return -1.0


# --- The item ------------------------------------------------------------------


func test_the_relic_is_in_the_catalogue() -> void:
	# Without this a saved relic cannot be rebuilt, and a stash holding one would
	# quietly lose it on the next load.
	var definition: RelicItem = _catalogue().find_definition(SEAL) as RelicItem
	(
		assert_object(definition)
		. override_failure_message(
			"the protection relic is not registered, so it cannot survive a save"
		)
		. is_not_null()
	)
	assert_bool(definition.protects_gear_on_death).is_true()


func test_it_arrives_with_five_uses() -> void:
	assert_int(_seal().charges_remaining).is_equal(5)


func test_it_costs_the_accessory_slot() -> void:
	# Wearing it means going without the Pallbearer's Cord and the carrying
	# capacity that comes with it: insurance paid in space rather than coin.
	assert_int(_catalogue().find_definition(SEAL).slot).is_equal(ItemSlot.Slot.ACCESSORY)


func test_it_is_small_enough_to_bank_in_the_safe_box() -> void:
	# The one item most worth protecting from a death should fit the container
	# that protects things from a death.
	var box: InventoryGrid = InventoryGrid.new(
		CarriedLoadout.SAFE_BOX_WIDTH, CarriedLoadout.SAFE_BOX_HEIGHT
	)
	assert_int(box.place_auto(_seal())).is_not_equal(InventoryGrid.NONE)


# --- How rare it is ------------------------------------------------------------


func test_only_the_elite_carries_it() -> void:
	(
		assert_float(_weight_of(load(HULK_LOOT), SEAL))
		. override_failure_message("the bone hulk does not drop the relic at all")
		. is_greater(0.0)
	)
	(
		assert_float(_weight_of(load(RATTLER_LOOT), SEAL))
		. override_failure_message("a common skeleton drops the protection relic")
		. is_equal_approx(-1.0, 0.001)
	)


func test_it_is_far_rarer_than_ordinary_loot() -> void:
	var table: LootTable = load(HULK_LOOT)
	var seal: float = _weight_of(table, SEAL)

	var ordinary: float = 0.0
	for entry in table.entries:
		if entry != null and entry.definition != null and entry.definition.id != SEAL:
			ordinary += entry.weight

	(
		assert_float(seal * 50.0)
		. override_failure_message(
			"the relic is not rare enough to be a story rather than a drop rate"
		)
		. is_less(ordinary)
	)


func test_a_hundred_hulks_rarely_give_one_up() -> void:
	# Weighting is one thing; what a player actually sees is another.
	var table: LootTable = load(HULK_LOOT)
	var found: int = 0

	for source in 100:
		for item in LootRoller.roll_for_source(table, 3, source, DeterministicRng.new(31)):
			if item.definition.id == SEAL:
				found += 1

	(
		assert_int(found)
		. override_failure_message(
			"a hundred elite kills produced %d relics, which is not ultra rare" % found
		)
		. is_less(4)
	)


# --- Charges -------------------------------------------------------------------


func test_spending_a_charge_leaves_the_rest() -> void:
	var seal: ItemInstance = _seal()
	assert_bool(seal.spend_charge()).is_true()
	assert_int(seal.charges_remaining).is_equal(4)


func test_a_spent_relic_refuses_to_spend_again() -> void:
	var seal: ItemInstance = _seal()
	for i in 5:
		seal.spend_charge()

	assert_bool(seal.has_charges()).is_false()
	(
		assert_bool(seal.spend_charge())
		. override_failure_message("a spent relic kept paying out")
		. is_false()
	)
	assert_int(seal.charges_remaining).is_equal(0)


func test_charges_survive_a_save() -> void:
	# Otherwise every reload is five fresh lives.
	var seal: ItemInstance = _seal()
	seal.spend_charge()
	seal.spend_charge()

	var restored: ItemInstance = ItemInstance.from_dictionary(seal.to_dictionary(), _catalogue())
	(
		assert_int(restored.charges_remaining)
		. override_failure_message("a reload refilled the relic")
		. is_equal(3)
	)


func test_a_save_cannot_hand_itself_more_charges_than_the_relic_has() -> void:
	var data: Dictionary = _seal().to_dictionary()
	data["charges_remaining"] = 9999

	var cheated: ItemInstance = ItemInstance.from_dictionary(data, _catalogue())
	assert_int(cheated.charges_remaining).is_equal(5)


func test_how_many_uses_are_left_is_readable_before_descending() -> void:
	# Carrying a spent seal and a full one is otherwise identical on screen, and
	# the difference is whether the next death costs everything.
	var seal: ItemInstance = _seal()
	assert_str(seal.get_display_name()).contains("(5)")

	seal.spend_charge()
	assert_str(seal.get_display_name()).contains("(4)")


func test_an_ordinary_item_says_nothing_about_charges() -> void:
	var sword: ItemInstance = ItemInstance.new(_catalogue().find_definition(&"iron_sword"))
	assert_str(sword.get_display_name()).not_contains("(")


# --- End to end ----------------------------------------------------------------


func test_the_authored_relic_actually_saves_a_run() -> void:
	# The rules are tested with a hand built relic. This proves the one that
	# ships is wired to them.
	var carried: CarriedLoadout = CarriedLoadout.new()
	carried.worn.equip(
		ItemSlot.Slot.WEAPON, ItemInstance.new(_catalogue().find_definition(&"iron_sword"))
	)
	var seal: ItemInstance = _seal()
	carried.safe_box.place_auto(seal)

	var result: RunSettlement.Result = RunSettlement.settle(carried, RunOutcome.Kind.DIED)

	(
		assert_bool(result.protected_by_relic)
		. override_failure_message("the shipped relic did not protect anything")
		. is_true()
	)
	assert_array(result.lost).is_empty()
	assert_int(seal.charges_remaining).is_equal(4)
