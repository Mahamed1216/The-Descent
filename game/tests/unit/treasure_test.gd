extends GdUnitTestSuite
## A floor's treasure (decision 0042): the rare decided once for the whole floor and hidden in its
## own sources, rather than rolled by every source. The server rolls the same rules; these hold
## the game's copy to them.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const LOOT: String = "res://src/resources/items/loot/%s.tres"

var _catalogue: ItemCatalogue


func before() -> void:
	_catalogue = load(CATALOGUE)


func _table(name: String) -> LootTable:
	return load(LOOT % name)


## A catacomb floor: urns, a tomb, rattlers, warriors and a hulk.
func _catacomb() -> Array[LootTable]:
	var tables: Array[LootTable] = []
	for index in 20:
		tables.append(_table("urn_loot"))
	tables.append(_table("tomb_loot"))
	for index in 10:
		tables.append(_table("rattler_loot"))
	for index in 6:
		tables.append(_table("warrior_loot"))
	tables.append(_table("hulk_loot"))
	return tables


func _roll(tables: Array[LootTable], depth: int, seed_value: int) -> Dictionary:
	return _catalogue.treasure.roll(
		tables, depth, _catalogue.library, DeterministicRng.new(seed_value).derive("treasure")
	)


func test_the_shipped_treasure_has_no_problems() -> void:
	assert_object(_catalogue.treasure).is_not_null()
	assert_array(Array(_catalogue.treasure.describe_problems())).is_empty()
	assert_array(_catalogue.treasure.kinds).is_not_empty()


func test_a_source_never_rolls_rare_or_better_itself() -> void:
	for table_name in ["urn_loot", "tomb_loot", "knight_loot", "sentinel_loot"]:
		var table: LootTable = _table(table_name)
		for seed_value in 300:
			for item in LootRoller.roll(table, 20, DeterministicRng.new(seed_value)):
				if item.definition.is_wearable():
					assert_int(item.rarity).is_less_equal(ItemRarity.Tier.UNCOMMON)


func test_a_source_never_rolls_a_unique_an_organ_or_a_relic_itself() -> void:
	for table_name in ["hulk_loot", "tomb_loot", "sentinel_loot", "lurker_loot"]:
		var table: LootTable = _table(table_name)
		for seed_value in 300:
			for item in LootRoller.roll(table, 20, DeterministicRng.new(seed_value)):
				assert_bool(LootTable.is_treasure_only(item.definition)).is_false()


func test_the_same_seed_hides_the_same_treasure() -> void:
	var first: Dictionary = _roll(_catacomb(), 3, 77)
	var second: Dictionary = _roll(_catacomb(), 3, 77)
	assert_array(first.keys()).is_equal(second.keys())
	for index: int in first:
		var ids: Array = (first[index] as Array).map(
			func(item: ItemInstance) -> StringName: return item.definition.id
		)
		var again: Array = (second[index] as Array).map(
			func(item: ItemInstance) -> StringName: return item.definition.id
		)
		assert_array(ids).is_equal(again)


func test_treasure_lies_only_where_it_could_be() -> void:
	var tables: Array[LootTable] = _catacomb()
	for seed_value in 400:
		var hidden: Dictionary = _roll(tables, 3, seed_value)
		for index: int in hidden:
			var table: LootTable = tables[index]
			for item: ItemInstance in hidden[index]:
				if item.definition is RecipeBookItem or item.definition is RecipePageItem:
					assert_float(table.library_chance).is_greater(0.0)
					continue
				var held: bool = table.entries.any(
					func(entry: LootEntry) -> bool: return entry.definition == item.definition
				)
				assert_bool(held).is_true()
				if not LootTable.is_treasure_only(item.definition):
					assert_int(item.rarity).is_greater_equal(ItemRarity.Tier.RARE)


func test_a_floor_holds_about_as_many_as_its_rate() -> void:
	var tables: Array[LootTable] = _catacomb()
	var floors: int = 2000
	var counts: Dictionary = {}
	for seed_value in floors:
		var hidden: Dictionary = _roll(tables, 3, seed_value)
		for index: int in hidden:
			for item: ItemInstance in hidden[index]:
				if (
					item.definition.is_wearable()
					and not LootTable.is_treasure_only(item.definition)
				):
					counts[item.rarity] = int(counts.get(item.rarity, 0)) + 1
	for kind in _catalogue.treasure.kinds:
		if kind.kind != TreasureKind.Kind.GEAR:
			continue
		var rate: float = kind.rate_at(3)
		var seen: float = float(counts.get(int(kind.rarity), 0)) / float(floors)
		assert_float(absf(seen - rate)).is_less_equal(4.0 * sqrt(rate / float(floors)) + 0.002)


func test_treasure_does_not_grow_with_the_floor() -> void:
	var once: Array[LootTable] = _catacomb()
	var twice: Array[LootTable] = _catacomb()
	twice.append_array(_catacomb())
	var small: int = 0
	var large: int = 0
	for seed_value in 600:
		for found: Array in _roll(once, 8, seed_value).values():
			small += found.size()
		for found: Array in _roll(twice, 8, seed_value).values():
			large += found.size()
	assert_float(absf(float(large - small)) / float(maxi(1, small))).is_less(0.1)


func test_a_book_of_a_tier_is_a_recipe_of_that_tier_found_there() -> void:
	var library: RecipeLibrary = _catalogue.library
	for seed_value in 100:
		var found: ItemDefinition = library.roll_of_tier(3, 8, DeterministicRng.new(seed_value))
		assert_object(found).is_not_null()
		var recipe: RecipeDefinition = (
			(found as RecipeBookItem).recipe
			if found is RecipeBookItem
			else (found as RecipePageItem).recipe
		)
		assert_int(recipe.tier).is_equal(3)
		assert_bool(recipe.found_at(8)).is_true()
	assert_object(library.roll_of_tier(9, 1, DeterministicRng.new(1))).is_null()


func test_a_kind_is_found_only_on_its_floors() -> void:
	var kind: TreasureKind = TreasureKind.new()
	kind.rate = 0.5
	kind.rate_per_depth = 0.1
	kind.min_depth = 4
	kind.max_depth = 6
	assert_float(kind.rate_at(3)).is_equal(0.0)
	assert_float(kind.rate_at(4)).is_equal_approx(0.5, 1e-6)
	assert_float(kind.rate_at(6)).is_equal_approx(0.7, 1e-6)
	assert_float(kind.rate_at(7)).is_equal(0.0)
