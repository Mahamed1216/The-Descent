extends GdUnitTestSuite
## Shields, trophies and draughts: what they are, what they are not, and the draught
## every run is issued and hands back.

const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"
const JAWBONE: String = "res://src/resources/items/trophies/hulk_jawbone.tres"
const DRAUGHT: String = "res://src/resources/items/consumables/healing_draught.tres"
const BUCKLER: String = "res://src/resources/items/shields/bone_buckler.tres"
const GRAVE_SHIELD: String = "res://src/resources/items/shields/grave_shield.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const RARITY_TABLE: String = "res://src/resources/items/catacombs_rarity_table.tres"
const CATALOGUE: String = "res://src/resources/items/catalogue.tres"


func _item(path: String) -> ItemInstance:
	return ItemInstance.new(load(path))


# --- What can be worn ---------------------------------------------------------


func test_a_skull_and_a_draught_cannot_be_worn() -> void:
	var loadout: Loadout = Loadout.new()
	for path in [SKULL, DRAUGHT]:
		var item: ItemInstance = _item(path)
		# Refused whichever slot is tried, including the one its number points at.
		for slot in ItemSlot.all():
			assert_object(loadout.equip(slot, item)).is_same(item)
		assert_array(loadout.get_equipped()).is_empty()


func test_a_shield_goes_in_the_off_hand_and_nowhere_else() -> void:
	var loadout: Loadout = Loadout.new()
	var buckler: ItemInstance = _item(BUCKLER)
	assert_object(loadout.equip(ItemSlot.Slot.WEAPON, buckler)).is_same(buckler)
	assert_object(loadout.equip(ItemSlot.Slot.OFFHAND, buckler)).is_null()
	assert_object(loadout.get_item(ItemSlot.Slot.OFFHAND)).is_same(buckler)


func test_the_shipped_shields_are_sound_and_guard_better_than_a_blade() -> void:
	var own: BlockProfile = load("res://src/resources/player/default_block_profile.tres")
	for path in [BUCKLER, GRAVE_SHIELD]:
		var shield: ShieldItem = load(path)
		assert_array(shield.describe_problems()).is_empty()
		assert_float(shield.guard.damage_reduction).is_greater(own.damage_reduction)
		assert_float(shield.guard.arc_degrees).is_greater(own.arc_degrees)
		assert_float(shield.guard.stamina_per_damage).is_less(own.stamina_per_damage)


func test_a_shield_with_no_guard_is_reported() -> void:
	var shield: ShieldItem = ShieldItem.new()
	shield.id = &"test_shield"
	shield.slot = ItemSlot.Slot.OFFHAND
	assert_array(shield.describe_problems()).is_not_empty()


# --- What never rolls ------------------------------------------------------------


func test_a_thing_never_worn_is_plain_and_as_rare_as_it_says() -> void:
	# A Keen draught would be a stat line on a thing that has no stats, so a thing never
	# worn carries no affix. Its rarity is how hard it is to come by: what its definition
	# fixes (the jawbone is an Uncommon ingredient now), or Common when it says nothing.
	# Decision 0039.
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var table: RarityTable = load(RARITY_TABLE)
	var expected: Dictionary = {
		SKULL: ItemRarity.Tier.COMMON,
		JAWBONE: ItemRarity.Tier.UNCOMMON,
		DRAUGHT: ItemRarity.Tier.COMMON,
	}
	for path: String in expected.keys():
		for seed_value in 60:
			var item: ItemInstance = ItemFactory.roll_any(
				load(path), 8, catalogue.affixes, table, DeterministicRng.new(seed_value)
			)
			assert_int(item.rarity).is_equal(int(expected[path]))
			assert_array(item.affixes).is_empty()


func test_a_sword_still_rolls_its_rarity() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var table: RarityTable = load(RARITY_TABLE)
	var seen: Dictionary = {}
	for seed_value in 80:
		var item: ItemInstance = ItemFactory.roll_any(
			load(SWORD), 8, catalogue.affixes, table, DeterministicRng.new(seed_value)
		)
		seen[item.rarity] = true
	assert_int(seen.size()).is_greater(1)


# --- Draughts --------------------------------------------------------------------


func test_a_draught_restores_three_quarters_and_never_more_than_is_missing() -> void:
	var draught: DraughtItem = load(DRAUGHT)
	assert_float(draught.heal_for(100.0, 90.0)).is_equal_approx(75.0, 0.001)
	assert_float(draught.heal_for(100.0, 20.0)).is_equal_approx(20.0, 0.001)
	assert_float(draught.heal_for(100.0, 0.0)).is_equal(0.0)


# --- Issued for the run ------------------------------------------------------------


func test_every_run_is_issued_one_draught() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	var issued: Array[ItemInstance] = RunProvisions.issue(carried, load(DRAUGHT))
	assert_int(issued.size()).is_equal(1)
	assert_bool(issued[0].issued).is_true()
	assert_bool(issued[0].definition is DraughtItem).is_true()
	assert_int(carried.bag.get_count()).is_equal(1)
	# Issued is not chosen: a run carrying only its draught brought nothing.
	assert_array(carried.chosen_items()).is_empty()


func test_a_bag_packed_full_is_issued_nothing() -> void:
	var carried: CarriedLoadout = CarriedLoadout.new()
	while carried.bag.place_auto(_item(SKULL)) != InventoryGrid.NONE:
		pass
	assert_array(RunProvisions.issue(carried, load(DRAUGHT))).is_empty()


func test_the_issued_draught_goes_back_whatever_happened() -> void:
	# Extracted undrunk it is not banked, so a draught handed out every run cannot
	# be saved up into a stash full of them; lost with the run, it costs nothing.
	for outcome in [RunOutcome.Kind.EXTRACTED, RunOutcome.Kind.DIED]:
		var carried: CarriedLoadout = CarriedLoadout.new()
		var draught: ItemInstance = RunProvisions.issue(carried, load(DRAUGHT))[0]
		var skull: ItemInstance = _item(SKULL)
		carried.bag.place_auto(skull)

		var result: RunSettlement.Result = RunSettlement.settle(carried, outcome)
		assert_array(result.handed_back).contains_exactly([draught])
		assert_array(result.to_stash).not_contains([draught])
		assert_array(result.lost).not_contains([draught])
		# The skull is treated like any other loot.
		if outcome == RunOutcome.Kind.EXTRACTED:
			assert_array(result.to_stash).contains([skull])
		else:
			assert_array(result.lost).contains([skull])


func test_being_issued_survives_a_save_and_old_saves_issued_nothing() -> void:
	var catalogue: ItemCatalogue = load(CATALOGUE)
	var draught: ItemInstance = _item(DRAUGHT)
	draught.issued = true
	var saved: Dictionary = draught.to_dictionary()
	assert_bool(ItemInstance.from_dictionary(saved, catalogue).issued).is_true()

	saved.erase("issued")
	assert_bool(ItemInstance.from_dictionary(saved, catalogue).issued).is_false()


# --- What the pack says ------------------------------------------------------------


func _texts(item: ItemInstance) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for line in ItemDescription.describe(item):
		texts.append(line.text)
	return texts


func test_a_shield_is_described_by_the_guard_it_gives() -> void:
	var shield: ItemInstance = _item(GRAVE_SHIELD)
	var guard: BlockProfile = (shield.definition as ShieldItem).guard
	var texts: PackedStringArray = _texts(shield)
	assert_array(texts).contains(["Held in the off hand"])
	assert_array(texts).contains(
		["Stops %d%% of a blocked blow" % roundi(guard.damage_reduction * 100.0)]
	)
	assert_array(texts).contains(["Guards %d degrees round you" % roundi(guard.arc_degrees)])
	assert_array(texts).contains(["Takes the off hand, where a torch goes"])


func test_a_trophy_says_what_it_fetches_and_is_never_worn() -> void:
	var texts: PackedStringArray = _texts(_item(JAWBONE))
	assert_array(texts).contains(["Carried in the pack, never worn"])
	assert_array(texts).contains(["Sells for %d gold" % (load(JAWBONE) as TrophyItem).value])
	for text in texts:
		assert_bool(text.begins_with("Condition")).is_false()


func test_a_draught_says_what_it_restores() -> void:
	var draught: ItemInstance = _item(DRAUGHT)
	draught.issued = true
	var texts: PackedStringArray = _texts(draught)
	assert_array(texts).contains(["Restores 75% of your health"])
	assert_array(texts).contains(["Issued for this run, and handed back at its end"])
