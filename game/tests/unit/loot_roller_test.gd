extends GdUnitTestSuite
## Guards loot generation, and the determinism trap that only shows up in play.


func _definition(id: StringName) -> ItemDefinition:
	var definition: ItemDefinition = ItemDefinition.new()
	definition.id = id
	definition.display_name = str(id)
	definition.grid_size = Vector2i.ONE
	definition.weight = 1.0
	return definition


func _entry(id: StringName, weight: float = 1.0, guaranteed: bool = false) -> LootEntry:
	var entry: LootEntry = LootEntry.new()
	entry.definition = _definition(id)
	entry.weight = weight
	entry.guaranteed = guaranteed
	return entry


func _rarity_table() -> RarityTable:
	var table: RarityTable = RarityTable.new()
	var band: RarityBand = RarityBand.new()
	band.rarity = ItemRarity.Tier.COMMON
	band.affix_min = 0
	band.affix_max = 0
	band.stat_affix_cap = 0
	band.quality_min = 0.2
	band.quality_max = 0.8
	band.loot_weight = 1.0
	table.bands = [band]
	return table


func _table(nothing: float = 0.0) -> LootTable:
	var table: LootTable = LootTable.new()
	table.entries = [_entry(&"bone", 3.0), _entry(&"coin", 1.0)]
	table.nothing_weight = nothing
	table.rolls_min = 1
	table.rolls_max = 1
	table.rarity_table = _rarity_table()
	return table


func _ids(items: Array[ItemInstance]) -> Array[String]:
	var ids: Array[String] = []
	for item in items:
		ids.append(String(item.definition.id))
	return ids


# --- Determinism -----------------------------------------------------------


func test_the_same_seed_drops_the_same_loot() -> void:
	var table: LootTable = _table()
	for seed_value in range(1, 60):
		var first: Array[ItemInstance] = LootRoller.roll(table, 2, DeterministicRng.new(seed_value))
		var second: Array[ItemInstance] = LootRoller.roll(
			table, 2, DeterministicRng.new(seed_value)
		)
		assert_array(_ids(second)).is_equal(_ids(first))


func test_loot_is_independent_of_the_order_sources_are_rolled() -> void:
	# The trap this guards against: if every corpse drew from one shared stream,
	# killing the same two skeletons in a different order would give different
	# drops from the same seed. It would pass every other test and fail in play.
	var table: LootTable = _table()

	var forwards: Array[Array] = []
	var floor_rng: DeterministicRng = DeterministicRng.new(4242)
	for source in [0, 1, 2]:
		forwards.append(_ids(LootRoller.roll_for_source(table, 2, source, floor_rng)))

	var backwards: Dictionary = {}
	var other_rng: DeterministicRng = DeterministicRng.new(4242)
	for source in [2, 1, 0]:
		backwards[source] = _ids(LootRoller.roll_for_source(table, 2, source, other_rng))

	for source in [0, 1, 2]:
		(
			assert_array(backwards[source])
			. override_failure_message(
				"source %d dropped differently when searched in another order" % source
			)
			. is_equal(forwards[source])
		)


func test_two_sources_do_not_all_drop_the_same_thing() -> void:
	var table: LootTable = _table()
	var floor_rng: DeterministicRng = DeterministicRng.new(9)
	var seen: Dictionary = {}
	for source in 30:
		seen[",".join(_ids(LootRoller.roll_for_source(table, 1, source, floor_rng)))] = true

	assert_int(seen.size()).is_greater(1)


# --- What drops ------------------------------------------------------------


func test_a_guaranteed_row_always_drops() -> void:
	var table: LootTable = _table()
	table.entries.append(_entry(&"skull", 0.0, true))

	for seed_value in range(1, 40):
		var dropped: Array[String] = _ids(
			LootRoller.roll(table, 1, DeterministicRng.new(seed_value))
		)
		(
			assert_array(dropped)
			. override_failure_message("seed %d dropped no guaranteed skull" % seed_value)
			. contains(["skull"])
		)


func test_a_chance_of_nothing_is_real() -> void:
	# A body that might genuinely have been empty is what makes missing loot
	# readable to another party.
	var table: LootTable = _table(40.0)
	var empty: int = 0

	for seed_value in range(1, 60):
		if LootRoller.roll(table, 1, DeterministicRng.new(seed_value)).is_empty():
			empty += 1

	assert_int(empty).is_greater(20)


func test_weighting_favours_the_heavier_row() -> void:
	var table: LootTable = _table()
	var bones: int = 0
	var rng: DeterministicRng = DeterministicRng.new(5)

	for index in 300:
		for item in LootRoller.roll(table, 1, rng.derive("x:%d" % index)):
			if item.definition.id == &"bone":
				bones += 1

	assert_int(bones).is_greater(180)


func test_depth_can_add_extra_rolls() -> void:
	var table: LootTable = _table()
	table.rolls_per_depth = 1.0

	var shallow: int = LootRoller.roll(table, 1, DeterministicRng.new(3)).size()
	var deep: int = LootRoller.roll(table, 5, DeterministicRng.new(3)).size()

	assert_int(deep).is_greater(shallow)


func test_a_row_can_drop_several_of_one_thing() -> void:
	var table: LootTable = _table()
	table.entries = [_entry(&"bone", 1.0)]
	table.entries[0].count_min = 3
	table.entries[0].count_max = 3

	assert_int(LootRoller.roll(table, 1, DeterministicRng.new(1)).size()).is_equal(3)


func test_dropped_items_are_fully_rolled() -> void:
	var table: LootTable = _table()
	var dropped: Array[ItemInstance] = LootRoller.roll(table, 3, DeterministicRng.new(11))

	assert_array(dropped).is_not_empty()
	for item in dropped:
		assert_float(item.quality).is_between(0.2, 0.8)
		assert_int(item.provenance.found_on_depth).is_equal(3)
		assert_float(item.get_weight()).is_greater(0.0)


# --- Degradation -----------------------------------------------------------


func test_a_null_table_drops_nothing_without_complaint() -> void:
	assert_array(LootRoller.roll(null, 1, DeterministicRng.new(1))).is_empty()


func test_an_empty_table_drops_nothing() -> void:
	var table: LootTable = LootTable.new()
	table.rarity_table = _rarity_table()
	assert_array(LootRoller.roll(table, 1, DeterministicRng.new(1))).is_empty()
	assert_str("\n".join(table.describe_problems())).contains("no entries")


func test_a_malformed_table_is_reported() -> void:
	var table: LootTable = _table()
	table.rolls_min = 5
	table.rolls_max = 1
	table.rarity_table = null
	table.entries.append(null)

	var problems: String = "\n".join(table.describe_problems())
	assert_str(problems).contains("rolls_min exceeds")
	assert_str(problems).contains("no rarity table")
	assert_str(problems).contains("null entry")


func test_a_malformed_row_is_reported() -> void:
	var entry: LootEntry = _entry(&"bone")
	entry.count_min = 4
	entry.count_max = 1
	assert_str("\n".join(entry.describe_problems())).contains("count_min exceeds")

	var empty: LootEntry = LootEntry.new()
	assert_str("\n".join(empty.describe_problems())).contains("no item")
