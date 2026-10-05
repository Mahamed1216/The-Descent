extends GdUnitTestSuite
## Loot that depends on the floor: rows that only drop from a given depth down, and
## tables that give more, and better, the deeper they are searched.

const ARMOUR_STAND: String = "res://src/resources/items/loot/armour_stand_loot.tres"
const TOMB: String = "res://src/resources/items/loot/tomb_loot.tres"
const WARRIOR: String = "res://src/resources/items/loot/warrior_loot.tres"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"
const RARITY: String = "res://src/resources/items/catacombs_rarity_table.tres"


## The ids of the rows in [param table] that start below the first floor.
func _deep_rows(table: LootTable) -> Array[StringName]:
	var ids: Array[StringName] = []
	for entry in table.entries:
		if entry.min_depth > 1:
			ids.append(entry.definition.id)
	return ids


func test_a_row_for_a_deeper_floor_never_drops_above_it() -> void:
	var table: LootTable = load(ARMOUR_STAND)
	var deep: Array[StringName] = _deep_rows(table)
	assert_array(deep).is_not_empty()
	var found_deep: int = 0
	for seed_value in 300:
		for item in LootRoller.roll(table, 1, DeterministicRng.new(seed_value)):
			assert_bool(deep.has(item.definition.id)).is_false()
		for item in LootRoller.roll(table, 4, DeterministicRng.new(seed_value)):
			if deep.has(item.definition.id):
				found_deep += 1
	assert_int(found_deep).is_greater(0)


func test_a_deep_row_is_left_out_rather_than_weighted_to_nothing() -> void:
	# At its own depth a table offers every row it has; above it, only the shallow ones,
	# and the chance of nothing is untouched.
	var table: LootTable = load(ARMOUR_STAND)
	assert_int(table.weighted_entries(1).size()).is_less(table.weighted_entries(3).size())
	assert_int(table.weighted_entries(99).size()).is_equal(table.entries.size())


func test_a_guaranteed_row_waits_for_its_floor_too() -> void:
	var table: LootTable = LootTable.new()
	table.rarity_table = load(RARITY)
	table.nothing_weight = 1.0
	table.rolls_min = 0
	table.rolls_max = 0
	var entry: LootEntry = LootEntry.new()
	entry.definition = load(SWORD)
	entry.guaranteed = true
	entry.min_depth = 3
	table.entries = [entry]
	assert_int(LootRoller.roll(table, 2, DeterministicRng.new(1)).size()).is_equal(0)
	assert_int(LootRoller.roll(table, 3, DeterministicRng.new(1)).size()).is_equal(1)


func test_deeper_floors_give_more() -> void:
	var table: LootTable = load(TOMB)
	var shallow: int = 0
	var deep: int = 0
	for seed_value in 200:
		shallow += LootRoller.roll(table, 1, DeterministicRng.new(seed_value)).size()
		deep += LootRoller.roll(table, 7, DeterministicRng.new(seed_value)).size()
	assert_int(deep).is_greater(shallow)


func test_tables_without_floors_roll_as_they_always_did() -> void:
	# Every row of the older tables starts on the first floor, so asking by depth changes
	# nothing about what they give at any depth.
	var table: LootTable = load(WARRIOR)
	for entry in table.entries:
		assert_int(entry.min_depth).is_equal(1)
	assert_int(table.weighted_entries(1).size()).is_equal(table.weighted_entries(9).size())


func test_a_row_below_the_first_floor_is_a_problem() -> void:
	var entry: LootEntry = LootEntry.new()
	entry.definition = load(SWORD)
	entry.min_depth = 0
	assert_array(Array(entry.describe_problems())).contains(["min_depth is below the first floor"])
