extends GdUnitTestSuite
## Guards the rarity ladder, and the rule that stops rare items being a stack of
## damage rolls.


func _band(rarity: int, affixes: int, stat_cap: int, trait_needed: bool) -> RarityBand:
	var band: RarityBand = RarityBand.new()
	band.rarity = rarity as ItemRarity.Tier
	band.affix_min = affixes
	band.affix_max = affixes
	band.stat_affix_cap = stat_cap
	band.requires_trait = trait_needed
	band.quality_min = 0.0
	band.quality_max = 1.0
	band.loot_weight = 1.0
	return band


func _table() -> RarityTable:
	var table: RarityTable = RarityTable.new()
	table.bands = [
		_band(ItemRarity.Tier.WORN, 0, 0, false),
		_band(ItemRarity.Tier.COMMON, 1, 1, false),
		_band(ItemRarity.Tier.RARE, 3, 2, false),
		_band(ItemRarity.Tier.LEGENDARY, 5, 2, true),
	]
	return table


# --- The ladder ------------------------------------------------------------


func test_the_ladder_has_all_ten_rungs_in_order() -> void:
	# The bible names ten. All exist as plumbing even though only Worn through
	# Legendary are authored as content in this phase.
	assert_int(ItemRarity.all().size()).is_equal(10)
	assert_str(ItemRarity.to_name(ItemRarity.Tier.WORN)).is_equal("Worn")
	assert_str(ItemRarity.to_name(ItemRarity.Tier.LEGENDARY)).is_equal("Legendary")
	assert_str(ItemRarity.to_name(ItemRarity.Tier.NAMED_UNIQUE)).is_equal("Named Unique")
	assert_int(ItemRarity.Tier.WORN).is_less(ItemRarity.Tier.NAMED_UNIQUE)


func test_an_unknown_rarity_is_reported_rather_than_crashing() -> void:
	assert_str(ItemRarity.to_name(99)).is_equal("unknown")
	assert_str(ItemRarity.to_name(-1)).is_equal("unknown")


func test_a_trait_is_guaranteed_from_legendary_upward() -> void:
	# "Legendary items guarantee an identity defining trait."
	assert_bool(ItemRarity.requires_trait(ItemRarity.Tier.RARE)).is_false()
	assert_bool(ItemRarity.requires_trait(ItemRarity.Tier.EPIC)).is_false()
	assert_bool(ItemRarity.requires_trait(ItemRarity.Tier.LEGENDARY)).is_true()
	assert_bool(ItemRarity.requires_trait(ItemRarity.Tier.MYTHIC)).is_true()
	assert_bool(ItemRarity.requires_trait(ItemRarity.Tier.NAMED_UNIQUE)).is_true()


func test_every_rung_has_its_own_colour() -> void:
	var seen: Dictionary = {}
	for rarity in ItemRarity.all():
		var colour: Color = ItemRarity.colour_for(rarity)
		assert_bool(seen.has(colour)).is_false()
		seen[colour] = true


# --- Bands -----------------------------------------------------------------


func test_a_band_rolls_quality_inside_its_own_window() -> void:
	var band: RarityBand = _band(ItemRarity.Tier.RARE, 3, 2, false)
	band.quality_min = 0.4
	band.quality_max = 0.7
	var rng: DeterministicRng = DeterministicRng.new(1)

	for i in 200:
		assert_float(band.roll_quality(rng)).is_between(0.4, 0.7)


func test_a_band_with_no_window_rolls_a_fixed_quality() -> void:
	var band: RarityBand = _band(ItemRarity.Tier.WORN, 0, 0, false)
	band.quality_min = 0.2
	band.quality_max = 0.2
	assert_float(band.roll_quality(DeterministicRng.new(1))).is_equal_approx(0.2, 0.001)


func test_overlapping_bands_let_a_good_rare_reach_a_poor_legendary() -> void:
	# The bible: "A high roll Rare can outperform a poor Legendary in raw use."
	# That is only possible if the windows overlap.
	var rare: RarityBand = _band(ItemRarity.Tier.RARE, 3, 2, false)
	rare.quality_min = 0.35
	rare.quality_max = 0.80

	var legendary: RarityBand = _band(ItemRarity.Tier.LEGENDARY, 5, 2, true)
	legendary.quality_min = 0.70
	legendary.quality_max = 1.00

	assert_float(rare.quality_max).is_greater(legendary.quality_min)


func test_affix_count_stays_inside_the_band() -> void:
	var band: RarityBand = _band(ItemRarity.Tier.RARE, 0, 2, false)
	band.affix_min = 2
	band.affix_max = 4
	var rng: DeterministicRng = DeterministicRng.new(7)

	for i in 100:
		assert_int(band.roll_affix_count(rng)).is_between(2, 4)


func test_depth_can_raise_a_bands_loot_weight() -> void:
	var band: RarityBand = _band(ItemRarity.Tier.EPIC, 2, 1, false)
	band.loot_weight = 1.0
	band.loot_weight_per_depth = 0.5

	assert_float(band.weight_at_depth(1)).is_equal_approx(1.0, 0.001)
	assert_float(band.weight_at_depth(5)).is_equal_approx(3.0, 0.001)
	# Depth below one cannot subtract weight.
	assert_float(band.weight_at_depth(0)).is_equal_approx(1.0, 0.001)


func test_a_malformed_band_is_reported() -> void:
	var band: RarityBand = _band(ItemRarity.Tier.RARE, 2, 1, false)
	band.affix_min = 5
	band.affix_max = 2
	assert_str("\n".join(band.describe_problems())).contains("affix_min")

	var legendary: RarityBand = _band(ItemRarity.Tier.LEGENDARY, 3, 1, false)
	assert_str("\n".join(legendary.describe_problems())).contains("guarantees a trait")


# --- Tables ----------------------------------------------------------------


func test_a_table_finds_the_band_for_a_rarity() -> void:
	var table: RarityTable = _table()
	assert_object(table.band_for(ItemRarity.Tier.RARE)).is_not_null()
	assert_int(table.band_for(ItemRarity.Tier.RARE).affix_max).is_equal(3)
	assert_object(table.band_for(ItemRarity.Tier.MYTHIC)).is_null()


func test_available_rarities_are_returned_in_ladder_order() -> void:
	(
		assert_array(_table().available_rarities())
		. is_equal(
			[
				ItemRarity.Tier.WORN,
				ItemRarity.Tier.COMMON,
				ItemRarity.Tier.RARE,
				ItemRarity.Tier.LEGENDARY,
			]
		)
	)


func test_rolling_a_rarity_is_deterministic_and_stays_in_the_table() -> void:
	var table: RarityTable = _table()
	var allowed: Array[int] = table.available_rarities()

	var first: Array[int] = []
	var second: Array[int] = []
	for i in 50:
		first.append(table.roll_rarity(1, DeterministicRng.new(i)))
		second.append(table.roll_rarity(1, DeterministicRng.new(i)))

	assert_array(second).is_equal(first)
	for rolled in first:
		assert_bool(allowed.has(rolled)).is_true()


func test_weighting_makes_common_things_common() -> void:
	var table: RarityTable = _table()
	table.band_for(ItemRarity.Tier.COMMON).loot_weight = 40.0
	table.band_for(ItemRarity.Tier.LEGENDARY).loot_weight = 0.1

	var rng: DeterministicRng = DeterministicRng.new(99)
	var commons: int = 0
	var legendaries: int = 0
	for i in 500:
		var rolled: int = table.roll_rarity(1, rng)
		if rolled == ItemRarity.Tier.COMMON:
			commons += 1
		elif rolled == ItemRarity.Tier.LEGENDARY:
			legendaries += 1

	assert_int(commons).is_greater(300)
	assert_int(legendaries).is_less(20)


func test_an_empty_table_degrades_rather_than_crashing() -> void:
	# A misconfigured table should produce a dull item, not end a run.
	var table: RarityTable = RarityTable.new()
	assert_int(table.roll_rarity(1, DeterministicRng.new(1))).is_equal(ItemRarity.Tier.COMMON)
	assert_str("\n".join(table.describe_problems())).contains("no bands")


func test_a_duplicated_band_is_reported() -> void:
	var table: RarityTable = _table()
	table.bands.append(_band(ItemRarity.Tier.RARE, 3, 2, false))
	assert_str("\n".join(table.describe_problems())).contains("defined twice")


func test_the_slot_vocabulary_covers_six_armour_pieces() -> void:
	# Six, because set bonuses tier at two, four and six. Fewer would make the
	# bible's two plus two plus two hybrid impossible to reward.
	assert_int(ItemSlot.ARMOUR.size()).is_equal(6)
	assert_bool(ItemSlot.is_armour(ItemSlot.Slot.CHEST)).is_true()
	assert_bool(ItemSlot.is_armour(ItemSlot.Slot.WEAPON)).is_false()
	assert_bool(ItemSlot.is_armour(ItemSlot.Slot.ACCESSORY)).is_false()
	assert_str(ItemSlot.to_name(ItemSlot.Slot.BACK)).is_equal("back")
	assert_str(ItemSlot.to_name(99)).is_equal("unknown")
