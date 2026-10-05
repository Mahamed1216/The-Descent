extends GdUnitTestSuite
## The crucible's content (decision 0039): every recipe sound, every book and page made from
## its recipe, every ingredient findable, and the rarer recipes capped.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"
const LOOT_DIR: String = "res://src/resources/items/loot"

var _catalogue: ItemCatalogue
var _library: RecipeLibrary


func before() -> void:
	_catalogue = load(CATALOGUE) as ItemCatalogue
	_library = RecipeLibrary.load_default()


func test_the_library_and_the_catalogue_have_no_problems() -> void:
	var problems: PackedStringArray = _library.describe_problems()
	assert_array(Array(problems)).override_failure_message("\n".join(problems)).is_empty()
	var everything: PackedStringArray = _catalogue.describe_problems()
	assert_array(Array(everything)).override_failure_message("\n".join(everything)).is_empty()


func test_there_are_recipes_at_every_rung_from_basic_to_one_of_a_kind() -> void:
	var tiers: Dictionary = {}
	for recipe in _library.recipes:
		tiers[recipe.tier] = int(tiers.get(recipe.tier, 0)) + 1
	for tier in range(1, 10):
		(
			assert_bool(tiers.has(tier))
			. override_failure_message("no recipe at tier %d" % tier)
			. is_true()
		)
	assert_int(_library.recipes.size()).is_greater_equal(30)


func test_every_recipe_has_its_book_and_three_pages_in_the_catalogue() -> void:
	for recipe in _library.recipes:
		var book: RecipeBookItem = _catalogue.find_definition(recipe.book_id()) as RecipeBookItem
		assert_object(book).override_failure_message("no book for %s" % recipe.id).is_not_null()
		assert_object(book.recipe).is_same(recipe)
		assert_int(book.fixed_rarity).is_equal(recipe.tier)
		for page in range(1, RecipeDefinition.PAGES + 1):
			var torn: RecipePageItem = (
				_catalogue.find_definition(recipe.page_id(page)) as RecipePageItem
			)
			(
				assert_object(torn)
				. override_failure_message("no page %d of %s" % [page, recipe.id])
				. is_not_null()
			)
			assert_int(torn.page).is_equal(page)
			assert_object(torn.recipe).is_same(recipe)


func test_the_pages_of_a_recipe_together_name_every_line_once() -> void:
	for recipe in _library.recipes:
		var named: int = 0
		for page in range(1, RecipeDefinition.PAGES + 1):
			var lines: Array[RecipeLine] = recipe.lines_on_page(page)
			(
				assert_bool(lines.is_empty())
				. override_failure_message("page %d of %s names nothing" % [page, recipe.id])
				. is_false()
			)
			named += lines.size()
		assert_int(named).is_equal(recipe.lines.size())


func test_basic_recipes_are_never_capped_and_rare_ones_always_are() -> void:
	for recipe in _library.recipes:
		if recipe.tier <= ItemRarity.Tier.UNCOMMON:
			(
				assert_int(recipe.book_cap)
				. override_failure_message("%s is basic" % recipe.id)
				. is_equal(0)
			)
		else:
			(
				assert_int(recipe.book_cap)
				. override_failure_message("%s is rare" % recipe.id)
				. is_greater(0)
			)
			assert_int(recipe.page_cap).is_equal(recipe.book_cap * RecipeDefinition.PAGES)


func test_the_rarer_the_recipe_the_fewer_its_copies() -> void:
	var cap_by_tier: Dictionary = {}
	for recipe in _library.recipes:
		if recipe.book_cap > 0:
			cap_by_tier[recipe.tier] = recipe.book_cap
	var tiers: Array = cap_by_tier.keys()
	tiers.sort()
	for index in range(1, tiers.size()):
		assert_int(int(cap_by_tier[tiers[index]])).is_less(int(cap_by_tier[tiers[index - 1]]))


func test_the_one_of_a_kind_recipe_exists_once_and_makes_one_thing_once() -> void:
	var found: int = 0
	for recipe in _library.recipes:
		if recipe.outcome.unique:
			found += 1
			assert_int(recipe.book_cap).is_equal(1)
			assert_int(recipe.outcome_cap).is_equal(1)
			assert_int(recipe.tier).is_equal(ItemRarity.Tier.NAMED_UNIQUE)
	assert_int(found).is_equal(1)


func test_what_the_crucible_makes_is_good() -> void:
	# The owner's rule: crafting burns tokens, so what it makes is worth it. No recipe that
	# makes something worn can make it below Uncommon, and most make Rare or better.
	for recipe in _library.recipes:
		if not recipe.rolls_rarity():
			continue
		for chance in recipe.rarity_chances():
			(
				assert_int(int(chance.x))
				. override_failure_message(
					"%s can make %s" % [recipe.id, ItemRarity.to_name(int(chance.x))]
				)
				. is_greater_equal(ItemRarity.Tier.UNCOMMON)
			)


func test_every_ingredient_in_a_recipe_can_be_found() -> void:
	var tables: Dictionary = _loot_tables()
	for recipe in _library.recipes:
		for line in recipe.lines:
			var ingredient: ItemDefinition = line.ingredient
			if ingredient is ReagentItem:
				for table: StringName in (ingredient as ReagentItem).found_in:
					(
						assert_bool(tables.has(table))
						. override_failure_message(
							"%s is found in %s, which is no loot table" % [ingredient.id, table]
						)
						. is_true()
					)
			else:
				(
					assert_bool(_dropped_by_a_table(ingredient.id, tables))
					. override_failure_message(
						"%s is in %s but nothing drops it" % [ingredient.id, recipe.id]
					)
					. is_true()
				)


func test_every_reagent_goes_into_some_recipe() -> void:
	var used: Dictionary = {}
	for recipe in _library.recipes:
		for line in recipe.lines:
			used[line.ingredient.id] = true
	for reagent in _catalogue.reagents():
		(
			assert_bool(used.has(reagent.id))
			. override_failure_message("%s is in no recipe" % reagent.id)
			. is_true()
		)


func test_a_library_roll_only_finds_recipes_found_at_that_depth() -> void:
	# Books are a floor's treasure, found by tier (decision 0042); every tier found on floor 2.
	var rng: DeterministicRng = DeterministicRng.new(31)
	for attempt in 400:
		var tier: int = 1 + attempt % 2
		var found: ItemDefinition = _library.roll_of_tier(tier, 2, rng.derive("try:%d" % attempt))
		assert_object(found).is_not_null()
		var recipe: RecipeDefinition = (
			(found as RecipeBookItem).recipe
			if found is RecipeBookItem
			else (found as RecipePageItem).recipe
		)
		(
			assert_bool(recipe.found_at(2))
			. override_failure_message("%s turned up on floor 2" % recipe.id)
			. is_true()
		)


func test_pages_are_found_more_often_than_books() -> void:
	var rng: DeterministicRng = DeterministicRng.new(5)
	var books: int = 0
	var pages: int = 0
	for attempt in 1000:
		var tier: int = 1 + attempt % 3
		var found: ItemDefinition = _library.roll_of_tier(tier, 8, rng.derive("try:%d" % attempt))
		if found is RecipeBookItem:
			books += 1
		elif found is RecipePageItem:
			pages += 1
	assert_int(pages).is_greater(books)
	assert_int(books).is_greater(0)


func test_a_reagent_only_turns_up_from_its_own_tables_and_floors() -> void:
	var urn: LootTable = load("%s/urn_loot.tres" % LOOT_DIR)
	var rng: DeterministicRng = DeterministicRng.new(77)
	var seen: Dictionary = {}
	for source in 400:
		for item in LootRoller.reagents_for_source(
			urn, &"urn_loot", _catalogue.reagents(), 2, source, rng
		):
			var reagent: ReagentItem = item.definition as ReagentItem
			assert_bool(reagent.found_at(&"urn_loot", 2)).is_true()
			seen[reagent.id] = true
	assert_bool(seen.has(&"grave_dust")).is_true()
	assert_bool(seen.has(&"glowmoss")).override_failure_message("abyss moss on floor 2").is_false()


func test_a_reagent_rolls_at_the_rarity_it_says() -> void:
	var star: ItemDefinition = _catalogue.find_definition(&"star_glass")
	var item: ItemInstance = ItemFactory.roll(star, 0, 20, [], null, DeterministicRng.new(1))
	assert_int(item.rarity).is_equal(ItemRarity.Tier.LEGENDARY)


static func _loot_tables() -> Dictionary:
	var tables: Dictionary = {}
	for file in DirAccess.get_files_at(LOOT_DIR):
		if file.ends_with(".tres"):
			tables[StringName(file.get_basename())] = load("%s/%s" % [LOOT_DIR, file])
	return tables


static func _dropped_by_a_table(id: StringName, tables: Dictionary) -> bool:
	for table: Variant in tables.values():
		for entry in (table as LootTable).entries:
			if entry != null and entry.definition != null and entry.definition.id == id:
				return true
	return false
