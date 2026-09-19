extends GdUnitTestSuite
## The "item generation is deterministic by seed" acceptance test.
##
## Also guards the composition pipeline: that quality scales every stat at once,
## that condition touches performance but not weight, and that a well rolled
## Rare really can beat a poorly rolled Legendary, as the design bible requires.

const SWEEP: int = 100


func _sword() -> WeaponItem:
	var sword: WeaponItem = WeaponItem.new()
	sword.id = &"test_sword"
	sword.display_name = "Test Sword"
	sword.slot = ItemSlot.Slot.WEAPON
	sword.family = &"sword"
	sword.grid_size = Vector2i(1, 3)
	sword.weight = 3.0
	sword.condition_range = Vector2(0.5, 1.0)
	sword.damage_scale_range = Vector2(0.8, 1.4)
	sword.guard_break_range = Vector2(1.0, 1.3)
	return sword


func _breastplate() -> ArmourItem:
	var armour: ArmourItem = ArmourItem.new()
	armour.id = &"test_plate"
	armour.display_name = "Test Plate"
	armour.slot = ItemSlot.Slot.CHEST
	armour.family = &"plate"
	armour.set_id = &"knight"
	armour.grid_size = Vector2i(2, 2)
	armour.weight = 9.0
	armour.reduction_slash = 1.0
	armour.reduction_pierce = 0.6
	armour.reduction_blunt = 0.4
	armour.protection_scale_range = Vector2(0.8, 1.2)
	armour.noise_multiplier = 1.4
	armour.move_multiplier = 0.92
	return armour


func _affix(id: StringName, kind: int, group: StringName = &"") -> AffixDefinition:
	var affix: AffixDefinition = AffixDefinition.new()
	affix.id = id
	affix.kind = kind as AffixDefinition.Kind
	affix.group = group
	return affix


func _pool() -> Array[AffixDefinition]:
	var sharp: AffixDefinition = _affix(&"sharp", AffixDefinition.Kind.STAT, &"edge")
	sharp.damage_scale = 1.15

	var light: AffixDefinition = _affix(&"light", AffixDefinition.Kind.PROPERTY, &"heft")
	light.weight_scale = 0.75

	var quiet: AffixDefinition = _affix(&"quiet", AffixDefinition.Kind.PROPERTY, &"sound")
	quiet.noise_scale = 0.6

	var silent: AffixDefinition = _affix(&"silent", AffixDefinition.Kind.TRAIT, &"sound_trait")
	silent.noise_scale = 0.0
	silent.min_rarity = ItemRarity.Tier.LEGENDARY

	return [sharp, light, quiet, silent]


func _table() -> RarityTable:
	var table: RarityTable = RarityTable.new()
	for rarity in [
		ItemRarity.Tier.WORN,
		ItemRarity.Tier.COMMON,
		ItemRarity.Tier.RARE,
		ItemRarity.Tier.LEGENDARY
	]:
		var band: RarityBand = RarityBand.new()
		band.rarity = rarity as ItemRarity.Tier
		band.affix_min = 0 if rarity == ItemRarity.Tier.WORN else 1
		band.affix_max = 1 if rarity < ItemRarity.Tier.RARE else 3
		band.stat_affix_cap = 1
		band.requires_trait = rarity >= ItemRarity.Tier.LEGENDARY
		band.quality_min = 0.0 if rarity == ItemRarity.Tier.WORN else 0.3
		band.quality_max = 0.4 if rarity == ItemRarity.Tier.WORN else 1.0
		band.loot_weight = 1.0
		table.bands.append(band)
	return table


# --- The acceptance test ---------------------------------------------------


func test_the_same_seed_rolls_an_identical_item() -> void:
	var pool: Array[AffixDefinition] = _pool()
	var table: RarityTable = _table()

	for seed_value in range(1, SWEEP + 1):
		var first: ItemInstance = ItemFactory.roll_any(
			_sword(), 3, pool, table, DeterministicRng.new(seed_value)
		)
		var second: ItemInstance = ItemFactory.roll_any(
			_sword(), 3, pool, table, DeterministicRng.new(seed_value)
		)

		(
			assert_int(second.rarity)
			. override_failure_message(
				"seed %d rolled a different rarity the second time" % seed_value
			)
			. is_equal(first.rarity)
		)
		assert_float(second.quality).is_equal_approx(first.quality, 0.00001)
		assert_float(second.condition).is_equal_approx(first.condition, 0.00001)
		assert_int(second.affixes.size()).is_equal(first.affixes.size())
		for index in first.affixes.size():
			assert_str(str(second.affixes[index].id)).is_equal(str(first.affixes[index].id))


func test_a_hundred_seeds_all_produce_a_legal_item() -> void:
	# Validity re-derived from the rules rather than taken from the factory.
	var pool: Array[AffixDefinition] = _pool()
	var table: RarityTable = _table()
	var failures: PackedStringArray = PackedStringArray()

	for seed_value in range(1, SWEEP + 1):
		var item: ItemInstance = ItemFactory.roll_any(
			_sword(), 3, pool, table, DeterministicRng.new(seed_value)
		)
		var problems: PackedStringArray = ItemFactory.describe_problems(item, table)
		if not problems.is_empty():
			failures.append("seed %d: %s" % [seed_value, ", ".join(problems)])

	(
		assert_array(failures)
		. override_failure_message(
			(
				"%d of %d seeds produced an illegal item:\n%s"
				% [failures.size(), SWEEP, "\n".join(failures)]
			)
		)
		. is_empty()
	)


func test_different_seeds_produce_different_items() -> void:
	var pool: Array[AffixDefinition] = _pool()
	var table: RarityTable = _table()
	var shapes: Dictionary = {}

	for seed_value in range(1, 40):
		var item: ItemInstance = ItemFactory.roll_any(
			_sword(), 3, pool, table, DeterministicRng.new(seed_value)
		)
		shapes["%d:%.3f:%d" % [item.rarity, item.quality, item.affixes.size()]] = true

	assert_int(shapes.size()).is_greater(10)


func test_one_stage_cannot_disturb_another() -> void:
	# Named streams exist so that changing how conditions roll cannot move which
	# affixes an item got. Rolling the same seed at a different depth must leave
	# quality and affixes untouched.
	var pool: Array[AffixDefinition] = _pool()
	var table: RarityTable = _table()

	var shallow: ItemInstance = ItemFactory.roll(
		_sword(), ItemRarity.Tier.RARE, 1, pool, table, DeterministicRng.new(77)
	)
	var deep: ItemInstance = ItemFactory.roll(
		_sword(), ItemRarity.Tier.RARE, 9, pool, table, DeterministicRng.new(77)
	)

	assert_float(deep.quality).is_equal_approx(shallow.quality, 0.00001)
	assert_int(deep.affixes.size()).is_equal(shallow.affixes.size())
	assert_int(deep.provenance.found_on_depth).is_equal(9)


# --- Composition -----------------------------------------------------------


func test_quality_scales_the_whole_item_at_once() -> void:
	var poor: ItemInstance = ItemInstance.new(_sword())
	poor.quality = 0.0
	var fine: ItemInstance = ItemInstance.new(_sword())
	fine.quality = 1.0

	assert_float(poor.get_stats().damage_scale).is_equal_approx(0.8, 0.001)
	assert_float(fine.get_stats().damage_scale).is_equal_approx(1.4, 0.001)
	assert_float(fine.get_stats().guard_break_scale).is_greater(poor.get_stats().guard_break_scale)


func test_a_high_roll_rare_can_beat_a_poor_legendary() -> void:
	# The design bible states this outright. It only holds because the quality
	# windows of neighbouring bands overlap.
	var rare: ItemInstance = ItemInstance.new(_sword())
	rare.rarity = ItemRarity.Tier.RARE
	rare.quality = 0.95

	var legendary: ItemInstance = ItemInstance.new(_sword())
	legendary.rarity = ItemRarity.Tier.LEGENDARY
	legendary.quality = 0.35

	(
		assert_float(rare.get_stats().damage_scale)
		. override_failure_message("a superb Rare should out-damage a poor Legendary")
		. is_greater(legendary.get_stats().damage_scale)
	)


func test_condition_wears_performance_but_not_weight() -> void:
	# A rusted sword swings worse. It is not lighter, and it is not worth less
	# to carry out through extraction.
	var pristine: ItemInstance = ItemInstance.new(_sword())
	pristine.set_condition(1.0)
	var battered: ItemInstance = ItemInstance.new(_sword())
	battered.set_condition(0.2)

	assert_float(battered.get_stats().damage_scale).is_less(pristine.get_stats().damage_scale)
	assert_float(battered.get_stats().weight).is_equal_approx(pristine.get_stats().weight, 0.001)


func test_a_ruined_item_still_does_something() -> void:
	# An item that does nothing is only a slower way of being empty handed.
	var ruined: ItemInstance = ItemInstance.new(_sword())
	ruined.set_condition(0.0)
	assert_float(ruined.get_stats().damage_scale).is_greater(0.0)
	assert_bool(ruined.is_broken()).is_true()


func test_affixes_apply_on_top_of_the_base() -> void:
	var plain: ItemInstance = ItemInstance.new(_sword())
	plain.quality = 0.5

	var sharpened: ItemInstance = ItemInstance.new(_sword())
	sharpened.quality = 0.5
	sharpened.affixes = [_pool()[0]]

	assert_float(sharpened.get_stats().damage_scale).is_greater(plain.get_stats().damage_scale)


func test_a_lightening_affix_reduces_carried_weight() -> void:
	var heavy: ItemInstance = ItemInstance.new(_sword())
	var light: ItemInstance = ItemInstance.new(_sword())
	light.affixes = [_pool()[1]]

	assert_float(light.get_weight()).is_less(heavy.get_weight())
	assert_float(light.get_weight()).is_equal_approx(3.0 * 0.75, 0.001)


func test_affix_order_cannot_change_the_result() -> void:
	# Each channel composes only one way, so the order affixes are applied in is
	# irrelevant. Without that the pipeline becomes a tangle nobody can predict.
	var pool: Array[AffixDefinition] = _pool()

	var forwards: ItemInstance = ItemInstance.new(_sword())
	forwards.affixes = [pool[0], pool[1], pool[2]]

	var backwards: ItemInstance = ItemInstance.new(_sword())
	backwards.affixes = [pool[2], pool[1], pool[0]]

	assert_float(backwards.get_stats().damage_scale).is_equal_approx(
		forwards.get_stats().damage_scale, 0.00001
	)
	assert_float(backwards.get_stats().weight).is_equal_approx(forwards.get_stats().weight, 0.00001)
	assert_float(backwards.get_stats().noise_multiplier).is_equal_approx(
		forwards.get_stats().noise_multiplier, 0.00001
	)


func test_armour_contributes_reductions_that_survive_composition() -> void:
	var plate: ItemInstance = ItemInstance.new(_breastplate())
	plate.quality = 1.0

	var stats: ItemStats = plate.get_stats()
	assert_float(stats.reduction_slash).is_greater(0.0)
	assert_float(stats.noise_multiplier).is_equal_approx(1.4, 0.001)
	assert_float(stats.move_multiplier).is_equal_approx(0.92, 0.001)

	# Converted once, and never to immunity.
	var resistances: Resistances = stats.to_resistances()
	assert_float(resistances.slash).is_less(1.0)
	assert_float(resistances.slash).is_greater(0.0)


func test_stats_are_cached_until_something_changes() -> void:
	var item: ItemInstance = ItemInstance.new(_sword())
	var first: ItemStats = item.get_stats()
	assert_object(item.get_stats()).is_same(first)

	item.set_condition(0.3)
	assert_object(item.get_stats()).is_not_same(first)


func test_an_item_with_no_definition_resolves_to_nothing_rather_than_crashing() -> void:
	var orphan: ItemInstance = ItemInstance.new(null)
	assert_float(orphan.get_stats().weight).is_equal_approx(0.0, 0.001)
	assert_str(orphan.get_display_name()).is_empty()
	assert_vector(orphan.get_grid_size()).is_equal(Vector2i.ONE)


func test_an_accessory_carries_capacity_that_wear_eats_into() -> void:
	# The accessory answers weight, which is the only reason it exists. It was
	# authored with a capacity bonus that nothing composed, so it did nothing.
	var cord: ArmourItem = ArmourItem.new()
	cord.id = &"test_cord"
	cord.slot = ItemSlot.Slot.ACCESSORY
	cord.grid_size = Vector2i.ONE
	cord.weight = 0.5
	cord.protection_scale_range = Vector2(1.0, 1.0)
	cord.carry_capacity_bonus = 10.0

	var pristine: ItemInstance = ItemInstance.new(cord)
	pristine.set_condition(1.0)
	assert_float(pristine.get_stats().carry_capacity_bonus).is_equal_approx(10.0, 0.001)

	# A frayed rope holds less, on the same curve as everything else an item does.
	var frayed: ItemInstance = ItemInstance.new(cord)
	frayed.set_condition(0.2)
	assert_float(frayed.get_stats().carry_capacity_bonus).is_less(10.0)
	assert_float(frayed.get_stats().carry_capacity_bonus).is_greater(0.0)
