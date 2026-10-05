extends GdUnitTestSuite
## The crucible's rules (decision 0039): a mixture makes something only when it is exactly a
## recipe; the book makes it certain, pages make it likelier, and nothing still sometimes
## works; every attempt costs its fee and uses up what went in.

const CATALOGUE: String = "res://src/resources/items/catalogue.tres"

var _catalogue: ItemCatalogue
var _library: RecipeLibrary
var _rules: CraftingRules


func before() -> void:
	_catalogue = load(CATALOGUE) as ItemCatalogue
	_library = RecipeLibrary.load_default()
	_rules = _library.rules


func _recipe(id: StringName) -> RecipeDefinition:
	return _library.find_recipe(id)


func _stash_with(ids: Array[StringName]) -> InventoryGrid:
	var stash: InventoryGrid = InventoryGrid.new(12, 10)
	for id in ids:
		stash.place_auto(ItemInstance.new(_catalogue.find_definition(id)))
	return stash


func test_a_mixture_is_its_recipe_only_when_it_is_exactly_the_recipe() -> void:
	var recipe: RecipeDefinition = _recipe(&"field_dressing")
	var exact: Dictionary = recipe.mixture()
	assert_object(Crafting.identify(_library, exact)).is_same(recipe)

	var more: Dictionary = exact.duplicate()
	more[&"corpse_moss"] = int(more[&"corpse_moss"]) + 1
	assert_object(Crafting.identify(_library, more)).is_null()
	assert_bool(Crafting.near_miss(_library, more)).is_true()

	var extra: Dictionary = exact.duplicate()
	extra[&"crypt_salt"] = 1
	assert_object(Crafting.identify(_library, extra)).is_null()
	assert_bool(Crafting.near_miss(_library, extra)).is_false()


func test_the_book_makes_it_certain_and_each_page_likelier() -> void:
	var known: Crafting.Knowledge = Crafting.Knowledge.new()
	assert_float(Crafting.chance_of(_rules, known)).is_equal_approx(0.25, 0.001)
	known.pages = [1]
	assert_float(Crafting.chance_of(_rules, known)).is_equal_approx(0.45, 0.001)
	known.pages = [1, 2, 3]
	assert_float(Crafting.chance_of(_rules, known)).is_equal_approx(0.85, 0.001)
	known.has_book = true
	assert_float(Crafting.chance_of(_rules, known)).is_equal(1.0)


func test_what_the_stash_knows_of_a_recipe_is_its_book_and_its_pages() -> void:
	var recipe: RecipeDefinition = _recipe(&"blacksteel")
	var stash: InventoryGrid = _stash_with(
		[recipe.page_id(1), recipe.page_id(3), recipe.page_id(3)]
	)
	var known: Crafting.Knowledge = Crafting.knowledge_of(recipe, stash)
	assert_bool(known.has_book).is_false()
	assert_array(known.pages).is_equal([1, 3])
	var shown: Array[bool] = Crafting.known_lines(recipe, known)
	for index in shown.size():
		assert_bool(shown[index]).is_equal(RecipeDefinition.page_of_line(index) != 2)

	stash.place_auto(ItemInstance.new(_catalogue.find_definition(recipe.book_id())))
	assert_bool(Crafting.knowledge_of(recipe, stash).has_book).is_true()


func test_the_fee_is_set_by_what_goes_in_and_nothing_else() -> void:
	var mixture: Dictionary = {&"grave_dust": 2, &"crypt_salt": 1, &"star_glass": 1}
	var expected: int = (
		_rules.fee_base
		+ _rules.unit_fee(ItemRarity.Tier.COMMON) * 2
		+ _rules.unit_fee(ItemRarity.Tier.UNCOMMON)
		+ _rules.unit_fee(ItemRarity.Tier.LEGENDARY)
	)
	assert_int(Crafting.fee_of(_rules, _catalogue, mixture)).is_equal(expected)


func test_a_mixture_is_refused_before_anything_is_spent() -> void:
	var stash: InventoryGrid = InventoryGrid.new(12, 10)
	var satchel: Satchel = Satchel.new()
	satchel.add(&"grave_dust", 3)
	var stock: Dictionary = Crafting.stock_of(satchel, stash)
	assert_int(Crafting.refusal(_rules, _catalogue, {}, stock, stash)).is_equal(
		Crafting.Refusal.EMPTY
	)
	assert_int(Crafting.refusal(_rules, _catalogue, {&"grave_dust": 4}, stock, stash)).is_equal(
		Crafting.Refusal.NOT_ENOUGH
	)
	assert_int(Crafting.refusal(_rules, _catalogue, {&"grave_dust": 10}, stock, stash)).is_equal(
		Crafting.Refusal.TOO_MUCH
	)
	assert_int(Crafting.refusal(_rules, _catalogue, {&"iron_sword": 1}, stock, stash)).is_equal(
		Crafting.Refusal.NOT_AN_INGREDIENT
	)
	var six: Dictionary = {}
	for id in [
		&"grave_dust", &"tallow_stub", &"corpse_moss", &"crypt_salt", &"rat_fat", &"glowmoss"
	]:
		six[id] = 1
	assert_int(Crafting.refusal(_rules, _catalogue, six, stock, stash)).is_equal(
		Crafting.Refusal.TOO_MANY_LINES
	)
	assert_int(Crafting.refusal(_rules, _catalogue, {&"grave_dust": 3}, stock, stash)).is_equal(
		Crafting.Refusal.NONE
	)


func test_a_full_stash_refuses_every_attempt_alike() -> void:
	var stash: InventoryGrid = InventoryGrid.new(2, 2)
	var satchel: Satchel = Satchel.new()
	satchel.add(&"grave_dust", 3)
	var stock: Dictionary = Crafting.stock_of(satchel, stash)
	assert_int(Crafting.refusal(_rules, _catalogue, {&"grave_dust": 1}, stock, stash)).is_equal(
		Crafting.Refusal.NO_ROOM
	)


func test_a_craft_from_the_book_always_takes_and_makes_what_the_recipe_says() -> void:
	var recipe: RecipeDefinition = _recipe(&"blacksteel")
	var known: Crafting.Knowledge = Crafting.Knowledge.new()
	known.has_book = true
	for seed_value in 40:
		var made: Crafting.Attempt = Crafting.attempt(
			_library, _catalogue, recipe.mixture(), known, DeterministicRng.new(seed_value)
		)
		assert_int(made.result).is_equal(Crafting.Result.CRAFTED)
		assert_int(made.items.size()).is_equal(recipe.outcome_count)
		var item: ItemInstance = made.items[0]
		assert_object(item.definition).is_same(recipe.outcome)
		assert_int(item.rarity).is_between(ItemRarity.Tier.RARE, ItemRarity.Tier.LEGENDARY)
		assert_float(item.condition).is_equal(1.0)
		assert_str(String(item.provenance.crafted_from)).is_equal("blacksteel")
		var problems: PackedStringArray = ItemFactory.describe_problems(item, _rules.rarity_table)
		assert_array(Array(problems)).override_failure_message("\n".join(problems)).is_empty()


func test_knowing_nothing_an_exact_mixture_takes_about_a_quarter_of_the_time() -> void:
	var recipe: RecipeDefinition = _recipe(&"bitter_remedy")
	var known: Crafting.Knowledge = Crafting.Knowledge.new()
	var took: int = 0
	for seed_value in 1000:
		var made: Crafting.Attempt = Crafting.attempt(
			_library, _catalogue, recipe.mixture(), known, DeterministicRng.new(seed_value)
		)
		if made.result == Crafting.Result.CRAFTED:
			took += 1
		else:
			assert_int(made.result).is_equal(Crafting.Result.METHOD_FAILED)
	assert_int(took).is_between(200, 300)


func test_an_attempt_that_is_no_recipe_says_how_close_it_came() -> void:
	var known: Crafting.Knowledge = Crafting.Knowledge.new()
	var rng: DeterministicRng = DeterministicRng.new(3)
	var wrong_measure: Dictionary = _recipe(&"bitter_remedy").mixture()
	wrong_measure[&"sewer_fungus"] = 1
	assert_int(Crafting.attempt(_library, _catalogue, wrong_measure, known, rng).result).is_equal(
		Crafting.Result.WRONG_MEASURE
	)
	var nonsense: Dictionary = {&"grave_dust": 1, &"glowmoss": 1}
	var made: Crafting.Attempt = Crafting.attempt(_library, _catalogue, nonsense, known, rng)
	assert_int(made.result).is_equal(Crafting.Result.NOTHING_STIRS)
	assert_int(made.fee).is_equal(Crafting.fee_of(_rules, _catalogue, nonsense))


func test_what_a_recipe_makes_comes_out_at_its_chances() -> void:
	var recipe: RecipeDefinition = _recipe(&"blacksteel")
	var counts: Dictionary = {}
	for seed_value in 2000:
		var rarity: int = recipe.roll_rarity(DeterministicRng.new(seed_value))
		counts[rarity] = int(counts.get(rarity, 0)) + 1
	for chance in recipe.rarity_chances():
		var share: float = float(counts.get(int(chance.x), 0)) / 2000.0
		assert_float(share).is_equal_approx(chance.y, 0.04)


func test_a_draught_recipe_makes_several_and_never_rolls_a_rarity() -> void:
	var recipe: RecipeDefinition = _recipe(&"field_dressing")
	var made: Array[ItemInstance] = Crafting.make(
		_library, _catalogue, recipe, DeterministicRng.new(9)
	)
	assert_int(made.size()).is_equal(3)
	for item in made:
		assert_object(item.definition).is_same(recipe.outcome)
		assert_int(item.rarity).is_equal(ItemRarity.Tier.COMMON)


func test_the_one_of_a_kind_recipe_makes_a_named_unique() -> void:
	var recipe: RecipeDefinition = _recipe(&"the_last_vow")
	var made: Array[ItemInstance] = Crafting.make(
		_library, _catalogue, recipe, DeterministicRng.new(1)
	)
	assert_int(made.size()).is_equal(1)
	assert_int(made[0].rarity).is_equal(ItemRarity.Tier.NAMED_UNIQUE)


func test_an_attempt_uses_up_reagents_and_trophies_and_nothing_more() -> void:
	var recipe: RecipeDefinition = _recipe(&"ossuary_buckler")
	var satchel: Satchel = Satchel.new()
	satchel.add(&"marrow_paste", 2)
	satchel.add(&"grave_dust", 5)
	var stash: InventoryGrid = _stash_with(
		[&"knucklebones", &"knucklebones", &"knucklebones", &"rattler_skull", &"hulk_jawbone"]
	)
	assert_bool(Crafting.consume(recipe.mixture(), satchel, stash)).is_true()
	assert_int(satchel.count(&"marrow_paste")).is_equal(1)
	assert_int(satchel.count(&"grave_dust")).is_equal(3)
	assert_int(Crafting.stock_of(satchel, stash).get(&"knucklebones", 0)).is_equal(1)
	assert_int(Crafting.stock_of(satchel, stash).get(&"rattler_skull", 0)).is_equal(0)
	assert_int(Crafting.stock_of(satchel, stash).get(&"hulk_jawbone", 0)).is_equal(0)


func test_nothing_is_used_up_when_something_is_missing() -> void:
	var satchel: Satchel = Satchel.new()
	satchel.add(&"grave_dust", 1)
	var stash: InventoryGrid = InventoryGrid.new(12, 10)
	assert_bool(Crafting.consume({&"grave_dust": 1, &"crypt_salt": 1}, satchel, stash)).is_false()
	assert_int(satchel.count(&"grave_dust")).is_equal(1)
