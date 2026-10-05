class_name Crafting
extends RefCounted
## The crucible's rules: what a mixture is, whether it takes, what it costs and what it makes.
## Decision 0039.
##
## A mixture is ingredients and how many of each. It makes something only when it is exactly a
## recipe: every line, in exactly its quantity, and nothing else. Whether it then takes
## depends on what is known of the recipe: the book makes it certain; each torn page held makes
## it likelier; knowing nothing, an exactly right mixture still takes now and then. Every
## attempt costs its fee and uses up what went in, whether it takes or not, and one that does
## not take says how close it came.
##
## Pure, like [RunSettlement]: the same rules decide offline here and online on the server,
## which is the copy that counts there.

## What an attempt came to.
enum Result {
	CRAFTED,
	METHOD_FAILED,
	WRONG_MEASURE,
	NOTHING_STIRS,
}

## Why an attempt is not made at all. Nothing is spent for a refusal.
enum Refusal {
	NONE,
	EMPTY,
	TOO_MANY_LINES,
	TOO_MUCH,
	NOT_AN_INGREDIENT,
	NOT_ENOUGH,
	NO_ROOM,
}

## What the crucible says for each result and each refusal.
const SAYS: Dictionary = {
	Result.CRAFTED: "It takes.",
	Result.METHOD_FAILED: "It almost took: the mixture was right, but not the method.",
	Result.WRONG_MEASURE: "Something stirs, then settles: the right things, wrongly measured.",
	Result.NOTHING_STIRS: "Nothing stirs. No recipe calls for these together.",
}
const REFUSES: Dictionary = {
	Refusal.EMPTY: "The crucible is empty.",
	Refusal.TOO_MANY_LINES: "The crucible holds no more than five different things.",
	Refusal.TOO_MUCH: "No recipe asks for that much of one thing.",
	Refusal.NOT_AN_INGREDIENT: "The crucible will not take that.",
	Refusal.NOT_ENOUGH: "You do not have that much of it.",
	Refusal.NO_ROOM: "Make room in the stash first: two cells wide and three tall.",
}


## What is known of one recipe, from what the stash holds.
class Knowledge:
	extends RefCounted

	var has_book: bool = false
	## The pages of it held, from 1, each once.
	var pages: Array[int] = []

	## Whether anything at all is known.
	func knows_any() -> bool:
		return has_book or not pages.is_empty()


## One attempt and what came of it.
class Attempt:
	extends RefCounted

	var result: int = Result.NOTHING_STIRS
	## The recipe the mixture was, or null when it was none.
	var recipe: RecipeDefinition = null
	## How likely it was to take, once it was a recipe.
	var chance: float = 0.0
	var fee: int = 0
	## What it made, when it took.
	var items: Array[ItemInstance] = []


## The recipe [param mixture] is exactly, or null.
static func identify(library: RecipeLibrary, mixture: Dictionary) -> RecipeDefinition:
	if library == null:
		return null
	for recipe in library.recipes:
		if recipe != null and _same(recipe.mixture(), mixture):
			return recipe
	return null


## Whether [param mixture] holds the same ingredients as some recipe, in other quantities.
static func near_miss(library: RecipeLibrary, mixture: Dictionary) -> bool:
	if library == null or mixture.is_empty():
		return false
	for recipe in library.recipes:
		if recipe != null and _same_keys(recipe.mixture(), mixture):
			return true
	return false


## What [param stash] knows of [param recipe]: its book, and which of its pages.
static func knowledge_of(recipe: RecipeDefinition, stash: InventoryGrid) -> Knowledge:
	var known: Knowledge = Knowledge.new()
	if recipe == null or stash == null:
		return known
	for placement in stash.get_placements():
		var definition: ItemDefinition = (
			null if placement.item == null else placement.item.definition
		)
		if definition is RecipeBookItem and (definition as RecipeBookItem).recipe == recipe:
			known.has_book = true
		elif definition is RecipePageItem and (definition as RecipePageItem).recipe == recipe:
			var page: int = (definition as RecipePageItem).page
			if not known.pages.has(page):
				known.pages.append(page)
	known.pages.sort()
	return known


## How likely an exactly right mixture is to take, from what is known of it.
static func chance_of(rules: CraftingRules, known: Knowledge) -> float:
	if known != null and known.has_book:
		return 1.0
	var pages: int = 0 if known == null else known.pages.size()
	return clampf(rules.chance_unknown + rules.chance_per_page * float(pages), 0.0, 1.0)


## Which of [param recipe]'s lines are known: all with its book, a page's lines with a page.
static func known_lines(recipe: RecipeDefinition, known: Knowledge) -> Array[bool]:
	var shown: Array[bool] = []
	if recipe == null:
		return shown
	for index in recipe.lines.size():
		var page: int = RecipeDefinition.page_of_line(index)
		shown.append(known != null and (known.has_book or known.pages.has(page)))
	return shown


## What an attempt with [param mixture] costs, in coin: the same whatever it turns out to be,
## so the price of an experiment says nothing about what it would make.
static func fee_of(rules: CraftingRules, catalogue: ItemCatalogue, mixture: Dictionary) -> int:
	var fee: int = rules.fee_base
	for id: Variant in mixture.keys():
		var definition: ItemDefinition = catalogue.find_definition(id as StringName)
		var rarity: int = 0 if definition == null else maxi(0, definition.fixed_rarity)
		fee += rules.unit_fee(rarity) * int(mixture[id])
	return fee


## Everything there is to put in: the satchel's reagents and the stash's trophies, by id.
static func stock_of(satchel: Satchel, stash: InventoryGrid) -> Dictionary:
	var stock: Dictionary = {}
	if satchel != null:
		for id in satchel.ids():
			stock[id] = satchel.count(id)
	if stash != null:
		for placement in stash.get_placements():
			if placement.item != null and placement.item.definition is TrophyItem:
				var id: StringName = placement.item.definition.id
				stock[id] = int(stock.get(id, 0)) + 1
	return stock


## Why [param mixture] cannot be tried at all, or [constant Refusal.NONE].
static func refusal(
	rules: CraftingRules,
	catalogue: ItemCatalogue,
	mixture: Dictionary,
	stock: Dictionary,
	stash: InventoryGrid
) -> int:
	if mixture.is_empty():
		return Refusal.EMPTY
	if mixture.size() > rules.max_lines:
		return Refusal.TOO_MANY_LINES
	for id: Variant in mixture.keys():
		var amount: int = int(mixture[id])
		if amount < 1 or amount > rules.max_quantity:
			return Refusal.TOO_MUCH
		var definition: ItemDefinition = catalogue.find_definition(id as StringName)
		if not (definition is ReagentItem or definition is TrophyItem):
			return Refusal.NOT_AN_INGREDIENT
		if int(stock.get(id, 0)) < amount:
			return Refusal.NOT_ENOUGH
	return Refusal.NONE if has_room(rules, stash) else Refusal.NO_ROOM


## Whether [param stash] has the free space every attempt asks for.
static func has_room(rules: CraftingRules, stash: InventoryGrid) -> bool:
	if stash == null:
		return false
	var probe_base: ItemDefinition = ItemDefinition.new()
	probe_base.grid_size = rules.room
	var probe: ItemInstance = ItemInstance.new(probe_base)
	return stash.find_fit(probe).found


## Makes one attempt: identifies the mixture, rolls whether it takes, and makes what it makes.
## Spends nothing and takes nothing away; the caller charges the fee and uses up the
## ingredients, whatever the result.
static func attempt(
	library: RecipeLibrary,
	catalogue: ItemCatalogue,
	mixture: Dictionary,
	known: Knowledge,
	rng: DeterministicRng
) -> Attempt:
	var made: Attempt = Attempt.new()
	made.fee = fee_of(library.rules, catalogue, mixture)
	made.recipe = identify(library, mixture)
	if made.recipe == null:
		made.result = (
			Result.WRONG_MEASURE if near_miss(library, mixture) else Result.NOTHING_STIRS
		)
		return made
	made.chance = chance_of(library.rules, known)
	if not rng.derive("takes").chance(made.chance):
		made.result = Result.METHOD_FAILED
		return made
	made.result = Result.CRAFTED
	made.items = make(library, catalogue, made.recipe, rng.derive("make"))
	return made


## What [param recipe] makes: its outcome, as many as it makes, each at a rarity its chances
## choose, fresh from the crucible.
static func make(
	library: RecipeLibrary,
	catalogue: ItemCatalogue,
	recipe: RecipeDefinition,
	rng: DeterministicRng
) -> Array[ItemInstance]:
	var made: Array[ItemInstance] = []
	if recipe == null or recipe.outcome == null:
		return made
	for index in recipe.outcome_count:
		var stream: DeterministicRng = rng.derive("item:%d" % index)
		var rarity: int = recipe.roll_rarity(stream.derive("rarity"))
		var item: ItemInstance = ItemFactory.roll(
			recipe.outcome,
			rarity,
			recipe.min_depth,
			catalogue.affixes,
			library.rules.rarity_table,
			stream
		)
		item.condition = 1.0
		item.provenance.found_on_depth = 0
		item.provenance.crafted_from = recipe.id
		made.append(item)
	return made


## Uses up [param mixture]: reagents from the satchel, trophies from the stash. Returns false,
## having used up nothing, if any of it is not there.
static func consume(mixture: Dictionary, satchel: Satchel, stash: InventoryGrid) -> bool:
	if not _all_there(mixture, satchel, stash):
		return false
	for id: Variant in mixture.keys():
		var wanted: int = int(mixture[id])
		var from_satchel: int = mini(wanted, satchel.count(id as StringName))
		satchel.take(id as StringName, from_satchel)
		var left: int = wanted - from_satchel
		for placement in stash.get_placements():
			if left == 0:
				break
			if placement.item != null and placement.item.definition.id == id:
				stash.take(stash.index_at(placement.origin))
				left -= 1
	return true


static func _all_there(mixture: Dictionary, satchel: Satchel, stash: InventoryGrid) -> bool:
	var stock: Dictionary = stock_of(satchel, stash)
	for id: Variant in mixture.keys():
		if int(stock.get(id, 0)) < int(mixture[id]):
			return false
	return true


static func _same(a: Dictionary, b: Dictionary) -> bool:
	if not _same_keys(a, b):
		return false
	for id: Variant in a.keys():
		if int(a[id]) != int(b[id]):
			return false
	return true


static func _same_keys(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for id: Variant in a.keys():
		if not b.has(id):
			return false
	return true
