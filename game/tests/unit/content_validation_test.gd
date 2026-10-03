extends GdUnitTestSuite
## Validates the content that actually ships, not test fixtures.
##
## Every other suite builds its own items to exercise a rule. These load the
## real `.tres` files and check them against the same rules, so a content
## mistake is a failing test rather than a surprise on floor four.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const RARITY_TABLE: String = "res://src/resources/items/catacombs_rarity_table.tres"
const KNIGHT_SET: String = "res://src/resources/items/sets/knight_set.tres"
const ASSASSIN_SET: String = "res://src/resources/items/sets/assassin_set.tres"
const ARCHER_SET: String = "res://src/resources/items/sets/archer_set.tres"

const LOOT_TABLES: Array[String] = [
	"res://src/resources/items/loot/rattler_loot.tres",
	"res://src/resources/items/loot/warrior_loot.tres",
	"res://src/resources/items/loot/hulk_loot.tres",
	"res://src/resources/items/loot/urn_loot.tres",
]


func _catalogue() -> ItemCatalogue:
	return load(CATALOGUE) as ItemCatalogue


func _rarity_table() -> RarityTable:
	return load(RARITY_TABLE) as RarityTable


# --- The shipped content is sound ------------------------------------------


func test_every_shipped_item_and_affix_is_sound() -> void:
	assert_array(_catalogue().describe_problems()).is_empty()


func test_the_shipped_rarity_table_is_sound() -> void:
	assert_array(_rarity_table().describe_problems()).is_empty()


func test_the_shipped_armour_sets_are_sound() -> void:
	assert_array((load(KNIGHT_SET) as ArmourSet).describe_problems()).is_empty()
	assert_array((load(ASSASSIN_SET) as ArmourSet).describe_problems()).is_empty()
	assert_array((load(ARCHER_SET) as ArmourSet).describe_problems()).is_empty()


func test_every_shipped_loot_table_is_sound() -> void:
	for path in LOOT_TABLES:
		var table: LootTable = load(path) as LootTable
		(
			assert_array(table.describe_problems())
			. override_failure_message("%s: %s" % [path, ", ".join(table.describe_problems())])
			. is_empty()
		)


# --- The roadmap asked for specific things ---------------------------------


func test_four_weapon_families_ship() -> void:
	var families: Dictionary = {}
	for definition in _catalogue().definitions:
		if definition is WeaponItem:
			families[definition.family] = true

	assert_int(families.size()).is_greater_equal(4)
	for family in [&"sword", &"dagger", &"axe", &"hammer"]:
		(
			assert_bool(families.has(family))
			. override_failure_message("the %s family is missing" % family)
			. is_true()
		)


func test_three_six_piece_armour_sets_and_the_dragonscale_ship() -> void:
	# The vertical slice needs two; the Archer set joined them for Keen Sense, and the Dragon
	# Crypt's elite dragonscale is four pieces.
	var counts: Dictionary = {}
	for definition in _catalogue().definitions:
		if definition is ArmourItem and definition.set_id != &"":
			counts[definition.set_id] = int(counts.get(definition.set_id, 0)) + 1

	assert_int(counts.size()).is_equal(4)
	assert_int(int(counts.get(&"knight", 0))).is_equal(6)
	assert_int(int(counts.get(&"assassin", 0))).is_equal(6)
	assert_int(int(counts.get(&"archer", 0))).is_equal(6)
	assert_int(int(counts.get(&"dragonscale", 0))).is_equal(4)


func test_an_accessory_ships() -> void:
	var accessories: int = 0
	for definition in _catalogue().definitions:
		if int(definition.slot) == ItemSlot.Slot.ACCESSORY:
			accessories += 1
	assert_int(accessories).is_greater_equal(1)


func test_each_set_covers_all_six_armour_slots() -> void:
	# A set missing a slot could never reach its six-piece rung.
	for set_id in [&"knight", &"assassin", &"archer"]:
		var slots: Dictionary = {}
		for definition in _catalogue().definitions:
			if definition is ArmourItem and definition.set_id == set_id:
				slots[int(definition.slot)] = true
		for slot in ItemSlot.ARMOUR:
			(
				assert_bool(slots.has(slot))
				. override_failure_message("%s has no %s piece" % [set_id, ItemSlot.to_name(slot)])
				. is_true()
			)


# --- Design bible rules, against real numbers ------------------------------


func test_the_axe_breaks_guards_better_than_anything_else() -> void:
	# "Axes break armor, shields, doors, and objects."
	var best: StringName = &""
	var highest: float = 0.0
	for definition in _catalogue().definitions:
		var weapon: WeaponItem = definition as WeaponItem
		if weapon == null:
			continue
		if weapon.guard_break_range.y > highest:
			highest = weapon.guard_break_range.y
			best = weapon.family

	assert_str(str(best)).is_equal("axe")


func test_the_hammer_is_the_only_blunt_family() -> void:
	# "Hammers punish plate and skeletons with stagger." Blunt is what the
	# catacomb dead take 1.5x from.
	for definition in _catalogue().definitions:
		var weapon: WeaponItem = definition as WeaponItem
		if weapon == null or weapon.light == null:
			continue
		if weapon.light.kind == DamageType.Kind.BLUNT:
			assert_str(str(weapon.family)).is_equal("hammer")


func test_the_dagger_is_the_fastest_and_lightest() -> void:
	# "Daggers are fast, quiet, and lethal from advantage."
	var dagger: WeaponItem = null
	var heaviest: float = 0.0
	for definition in _catalogue().definitions:
		var weapon: WeaponItem = definition as WeaponItem
		if weapon == null:
			continue
		if weapon.family == &"dagger":
			dagger = weapon
		heaviest = maxf(heaviest, weapon.weight)

	assert_object(dagger).is_not_null()
	assert_float(dagger.weight).is_less(heaviest)
	assert_float(dagger.light.windup).is_less(0.15)


func test_plate_is_loud_and_leather_is_quiet() -> void:
	# "Heavy armour protects well but is loud... Light armour improves mobility
	# and stealth but provides little forgiveness."
	for definition in _catalogue().definitions:
		var armour: ArmourItem = definition as ArmourItem
		if armour == null or armour.set_id == &"":
			continue
		# Dragonscale is plate too, if lighter: it is heard coming.
		if armour.set_id in [&"knight", &"dragonscale"]:
			(
				assert_float(armour.noise_multiplier)
				. override_failure_message("%s should be loud" % armour.id)
				. is_greater(1.0)
			)
			assert_float(armour.reduction_slash).is_greater(0.15)
		else:
			(
				assert_float(armour.noise_multiplier)
				. override_failure_message("%s should be quiet" % armour.id)
				. is_less(1.0)
			)


func test_a_full_knight_set_outprotects_a_full_assassin_set() -> void:
	var sets: Array[ArmourSet] = [load(KNIGHT_SET), load(ASSASSIN_SET)]
	assert_float(_full_set_reduction(sets, &"knight")).is_greater(
		_full_set_reduction(sets, &"assassin")
	)


func test_a_full_assassin_set_is_far_quieter_than_a_knight_set() -> void:
	var sets: Array[ArmourSet] = [load(KNIGHT_SET), load(ASSASSIN_SET)]
	var quiet: float = _full_set_noise(sets, &"assassin")
	var loud: float = _full_set_noise(sets, &"knight")

	assert_float(quiet).is_less(loud * 0.5)
	assert_float(quiet).is_less(0.2)


func test_the_archer_set_sits_between_plate_and_cloth() -> void:
	# Leather: more forgiving than the Assassin's cloth, quieter than the Knight's
	# plate, and neither the best at hiding nor at taking a blow.
	var sets: Array[ArmourSet] = [load(KNIGHT_SET), load(ASSASSIN_SET), load(ARCHER_SET)]
	var archer_guard: float = _full_set_reduction(sets, &"archer")
	assert_float(archer_guard).is_greater(_full_set_reduction(sets, &"assassin"))
	assert_float(archer_guard).is_less(_full_set_reduction(sets, &"knight"))

	var archer_noise: float = _full_set_noise(sets, &"archer")
	assert_float(archer_noise).is_greater(_full_set_noise(sets, &"assassin"))
	assert_float(archer_noise).is_less(_full_set_noise(sets, &"knight"))


func test_the_darkness_sight_rungs_are_the_ones_the_owner_asked_for() -> void:
	# Keen Sense and the Assassin's stillness sight, at four pieces, with the
	# numbers the owner settled on. A tuning pass that moved them should change
	# this test on purpose, not by accident.
	var archer: SetBonusTier = (load(ARCHER_SET) as ArmourSet).tiers_for(4).back()
	assert_int(archer.pieces_required).is_equal(4)
	assert_float(archer.still_darkness_sight).is_equal_approx(2.5, 0.001)
	assert_float(archer.moving_darkness_sight).is_equal_approx(1.8, 0.001)

	var assassin: SetBonusTier = (load(ASSASSIN_SET) as ArmourSet).tiers_for(4).back()
	assert_int(assassin.pieces_required).is_equal(4)
	assert_float(assassin.still_darkness_sight).is_equal_approx(3.0, 0.001)
	assert_float(assassin.moving_darkness_sight).is_equal_approx(1.0, 0.001)

	# Nothing below four pieces sees further in the dark.
	for path in [ARCHER_SET, ASSASSIN_SET, KNIGHT_SET]:
		for tier in (load(path) as ArmourSet).tiers_for(3):
			assert_float(tier.still_darkness_sight).is_equal(1.0)
			assert_float(tier.moving_darkness_sight).is_equal(1.0)


func test_the_shipped_legendary_band_guarantees_a_trait() -> void:
	var band: RarityBand = _rarity_table().band_for(ItemRarity.Tier.LEGENDARY)
	assert_object(band).is_not_null()
	assert_bool(band.requires_trait).is_true()
	assert_int(band.stat_affix_cap).is_less(band.affix_max)


func test_the_shipped_bands_overlap_so_a_good_rare_beats_a_poor_legendary() -> void:
	var rare: RarityBand = _rarity_table().band_for(ItemRarity.Tier.RARE)
	var legendary: RarityBand = _rarity_table().band_for(ItemRarity.Tier.LEGENDARY)
	assert_float(rare.quality_max).is_greater(legendary.quality_min)


func test_legendary_is_genuinely_rare_in_the_catacombs() -> void:
	var table: RarityTable = _rarity_table()
	var rng: DeterministicRng = DeterministicRng.new(31337)
	var legendaries: int = 0

	for index in 2000:
		if table.roll_rarity(1, rng.derive("r:%d" % index)) >= ItemRarity.Tier.LEGENDARY:
			legendaries += 1

	assert_int(legendaries).is_less(30)


func _full_set_reduction(sets: Array[ArmourSet], set_id: StringName) -> float:
	var loadout: Loadout = Loadout.new(sets, 20.0)
	for definition in _catalogue().definitions:
		var armour: ArmourItem = definition as ArmourItem
		if armour != null and armour.set_id == set_id:
			var piece: ItemInstance = ItemInstance.new(armour)
			piece.quality = 1.0
			piece.set_condition(1.0)
			loadout.equip(int(armour.slot), piece)
	return loadout.summarise().stats.reduction_slash


func _full_set_noise(sets: Array[ArmourSet], set_id: StringName) -> float:
	var loadout: Loadout = Loadout.new(sets, 20.0)
	for definition in _catalogue().definitions:
		var armour: ArmourItem = definition as ArmourItem
		if armour != null and armour.set_id == set_id:
			var piece: ItemInstance = ItemInstance.new(armour)
			piece.quality = 1.0
			piece.set_condition(1.0)
			loadout.equip(int(armour.slot), piece)
	return loadout.summarise().get_noise_multiplier()
