class_name RecipeLibrary
extends Resource
## Every recipe, the crucible's rules, and the books and pages made from them. Decision 0039.
##
## The books and torn pages are items like any other, found on floors, carried, banked and one
## day sold, but nothing about them is authored twice: each is made here, once, from its
## recipe. [ItemCatalogue] asks this library for any id it does not hold itself, so a saved
## book loads like a saved sword.
##
## They are found as a floor's treasure (see [TreasureTable]): a floor may hide a book or page
## of a tier, and which recipe is chosen here, among those of that tier found at that depth, by
## find weight, then the whole book or one of its pages, by the tier. Decision 0042.

const DEFAULT_PATH: String = "res://src/resources/crafting/library.tres"

## How a book and a page are drawn until they are given art of their own.
const BOOK_LOOK: StringName = &"recipe_book"
const PAGE_LOOK: StringName = &"recipe_page"

static var _default: RecipeLibrary = null

@export var rules: CraftingRules
@export var recipes: Array[RecipeDefinition] = []

var _items: Dictionary = {}
var _ordered: Array[ItemDefinition] = []
var _built: bool = false


## The library the game ships with.
static func load_default() -> RecipeLibrary:
	if _default == null and ResourceLoader.exists(DEFAULT_PATH):
		_default = load(DEFAULT_PATH) as RecipeLibrary
	return _default


## The recipe called [param id], or null.
func find_recipe(id: StringName) -> RecipeDefinition:
	for recipe in recipes:
		if recipe != null and recipe.id == id:
			return recipe
	return null


## Every book and torn page, made once and kept, books first.
func item_definitions() -> Array[ItemDefinition]:
	_build()
	return _ordered


## The book or page called [param id], or null.
func find_item(id: StringName) -> ItemDefinition:
	_build()
	return _items.get(id, null) as ItemDefinition


## The book of [param recipe].
func book_for(recipe: RecipeDefinition) -> RecipeBookItem:
	return null if recipe == null else find_item(recipe.book_id()) as RecipeBookItem


## Torn page [param page] of [param recipe].
func page_for(recipe: RecipeDefinition, page: int) -> RecipePageItem:
	return null if recipe == null else find_item(recipe.page_id(page)) as RecipePageItem


## A book or torn page of a [param tier] recipe found at [param depth], or null when no recipe
## of that tier is found there: the recipe by find weight, then the book or a page by the tier.
func roll_of_tier(tier: int, depth: int, rng: DeterministicRng) -> ItemDefinition:
	var here: Array[RecipeDefinition] = []
	var weights: PackedFloat32Array = PackedFloat32Array()
	var total: float = 0.0
	for recipe in recipes:
		if recipe != null and recipe.tier == tier and recipe.found_at(depth):
			here.append(recipe)
			weights.append(maxf(0.0, recipe.find_weight))
			total += maxf(0.0, recipe.find_weight)
	if here.is_empty() or total <= 0.0:
		return null
	var recipe: RecipeDefinition = here[rng.derive("recipe").pick_weighted_index(weights)]
	var share: float = 0.0 if rules == null else rules.book_share_for(recipe.tier)
	if rng.derive("book").chance(share):
		return book_for(recipe)
	return page_for(recipe, rng.derive("page").next_int(1, RecipeDefinition.PAGES))


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if rules == null:
		problems.append("the recipe library has no rules")
	else:
		problems.append_array(rules.describe_problems())
	var ids: Dictionary = {}
	var mixtures: Dictionary = {}
	for recipe in recipes:
		if recipe == null:
			problems.append("null recipe in the library")
			continue
		problems.append_array(recipe.describe_problems())
		if ids.has(recipe.id):
			problems.append("two recipes called %s" % recipe.id)
		ids[recipe.id] = true
		# Two recipes taking the same mixture would make one of them unreachable, and which one
		# would depend on the order of a list.
		var key: String = _mixture_key(recipe.mixture())
		if mixtures.has(key):
			problems.append("%s and %s take the same mixture" % [mixtures[key], recipe.id])
		mixtures[key] = recipe.id
		if rules != null:
			for line in recipe.lines:
				if line != null and line.quantity > rules.max_quantity:
					problems.append(
						"%s asks for more of one thing than a mixture holds" % recipe.id
					)
			if recipe.lines.size() > rules.max_lines:
				problems.append("%s has more lines than a mixture holds" % recipe.id)
	return problems


## A mixture as text, the same for the same ingredients in any order.
static func _mixture_key(mixture: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for id: Variant in mixture.keys():
		parts.append("%s=%d" % [id, int(mixture[id])])
	parts.sort()
	return ",".join(parts)


func _build() -> void:
	if _built:
		return
	_built = true
	for recipe in recipes:
		if recipe == null:
			continue
		var book: RecipeBookItem = _make_book(recipe)
		_items[book.id] = book
		_ordered.append(book)
	for recipe in recipes:
		if recipe == null:
			continue
		for page in range(1, RecipeDefinition.PAGES + 1):
			var torn: RecipePageItem = _make_page(recipe, page)
			_items[torn.id] = torn
			_ordered.append(torn)


static func _make_book(recipe: RecipeDefinition) -> RecipeBookItem:
	var book: RecipeBookItem = RecipeBookItem.new()
	book.recipe = recipe
	book.id = recipe.book_id()
	book.display_name = recipe.title
	book.description = recipe.description
	book.family = &"recipe_book"
	book.tier = clampi(recipe.tier, 1, 10)
	book.grid_size = Vector2i(1, 2)
	book.weight = 0.8
	book.condition_range = Vector2(1.0, 1.0)
	book.fixed_rarity = recipe.tier
	book.look = BOOK_LOOK
	book.look_tint = _tint_for(recipe.tier)
	return book


static func _make_page(recipe: RecipeDefinition, page: int) -> RecipePageItem:
	var torn: RecipePageItem = RecipePageItem.new()
	torn.recipe = recipe
	torn.page = page
	torn.id = recipe.page_id(page)
	torn.display_name = "%s, page %d" % [recipe.title, page]
	torn.description = "Torn from %s. It names part of what goes in." % recipe.title
	torn.family = &"recipe_page"
	torn.tier = clampi(recipe.tier, 1, 10)
	torn.grid_size = Vector2i(1, 1)
	torn.weight = 0.05
	torn.condition_range = Vector2(1.0, 1.0)
	torn.fixed_rarity = recipe.tier
	torn.look = PAGE_LOOK
	torn.look_tint = _tint_for(recipe.tier)
	return torn


## A book's binding takes its rarity's colour, softened so the leather still reads as leather.
static func _tint_for(tier: int) -> Color:
	var colour: Color = ItemRarity.COLOURS[clampi(tier, 0, ItemRarity.COLOURS.size() - 1)]
	return colour.lerp(Color.WHITE, 0.25)
