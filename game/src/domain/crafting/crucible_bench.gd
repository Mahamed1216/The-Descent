class_name CrucibleBench
extends RefCounted
## The crucible at work: the recipe chosen, the mixture in it, and what an attempt would cost
## and could make. Decision 0039.
##
## Holds no rules of its own; [Crafting] decides. This is what the crucible screen shows and
## changes, kept apart from the screen so it can be tested without one. It shows only what is
## known: a recipe's chances and how likely it is to take are shown for a recipe chosen from its
## book or pages, and an experiment shows its fee and nothing else, since saying more would
## say what the mixture is.


## What the crucible would do with the mixture as it stands.
class Preview:
	extends RefCounted

	var fee: int = 0
	var refusal: int = Crafting.Refusal.NONE
	## The recipe chosen, or null for an experiment.
	var recipe: RecipeDefinition = null
	## Whether the mixture is exactly the chosen recipe as far as it is known.
	var matches_recipe: bool = false
	## How likely the chosen recipe is to take, when the mixture matches it.
	var chance: float = 0.0
	## The chosen recipe's rarity chances, rarest last.
	var rarities: Array[Vector2] = []


## One line of a chosen recipe as the crucible shows it.
class Line:
	extends RefCounted

	var ingredient: ItemDefinition = null
	## How much of it the recipe wants, or 0 when that line is not known.
	var quantity: int = 0
	var known: bool = false
	var held: int = 0


var library: RecipeLibrary
var catalogue: ItemCatalogue
var satchel: Satchel
var stash: InventoryGrid

## The recipe chosen, or null for an experiment.
var recipe: RecipeDefinition = null

## What is in the crucible: ingredient id to how many.
var mixture: Dictionary = {}


func _init(
	from_library: RecipeLibrary,
	from_catalogue: ItemCatalogue,
	from_satchel: Satchel,
	from_stash: InventoryGrid
) -> void:
	library = from_library
	catalogue = from_catalogue
	satchel = from_satchel
	stash = from_stash


## Every recipe the stash knows something of, by its book or a page: rarest first, then by name.
func known_recipes() -> Array[RecipeDefinition]:
	var known: Array[RecipeDefinition] = []
	for candidate in library.recipes:
		if candidate != null and Crafting.knowledge_of(candidate, stash).knows_any():
			known.append(candidate)
	known.sort_custom(_rarer_first)
	return known


## What is known of [param of_recipe].
func knowledge(of_recipe: RecipeDefinition) -> Crafting.Knowledge:
	return Crafting.knowledge_of(of_recipe, stash)


## Every ingredient there is to put in, rarest first, then by name.
func ingredients() -> Array[ItemDefinition]:
	var held: Array[ItemDefinition] = []
	var stock: Dictionary = Crafting.stock_of(satchel, stash)
	for id: Variant in stock.keys():
		var definition: ItemDefinition = catalogue.find_definition(id as StringName)
		if definition != null and int(stock[id]) > 0:
			held.append(definition)
	held.sort_custom(
		func(a: ItemDefinition, b: ItemDefinition) -> bool:
			if a.fixed_rarity != b.fixed_rarity:
				return a.fixed_rarity > b.fixed_rarity
			return a.display_name < b.display_name
	)
	return held


## How many of [param id] there are to put in.
func held(id: StringName) -> int:
	return int(Crafting.stock_of(satchel, stash).get(id, 0))


## Chooses [param chosen] and fills the crucible with what is known of it, or empties it for an
## experiment when [param chosen] is null.
func choose(chosen: RecipeDefinition) -> void:
	recipe = chosen
	mixture.clear()
	if chosen == null:
		return
	var shown: Array[bool] = Crafting.known_lines(chosen, knowledge(chosen))
	for index in chosen.lines.size():
		if shown[index]:
			mixture[chosen.lines[index].ingredient.id] = chosen.lines[index].quantity


## Puts one more of [param id] in. Returns false when there is no more of it, or no room.
func add(id: StringName) -> bool:
	var amount: int = int(mixture.get(id, 0))
	if amount >= held(id) or amount >= library.rules.max_quantity:
		return false
	if amount == 0 and mixture.size() >= library.rules.max_lines:
		return false
	mixture[id] = amount + 1
	return true


## Takes one of [param id] back out.
func remove(id: StringName) -> bool:
	var amount: int = int(mixture.get(id, 0))
	if amount <= 0:
		return false
	if amount == 1:
		mixture.erase(id)
	else:
		mixture[id] = amount - 1
	return true


func clear() -> void:
	mixture.clear()


## The chosen recipe's lines as the crucible shows them: known ones with their quantity, the
## rest as unknown.
func lines() -> Array[Line]:
	var shown: Array[Line] = []
	if recipe == null:
		return shown
	var known: Array[bool] = Crafting.known_lines(recipe, knowledge(recipe))
	for index in recipe.lines.size():
		var line: Line = Line.new()
		line.known = known[index]
		line.ingredient = recipe.lines[index].ingredient if line.known else null
		line.quantity = recipe.lines[index].quantity if line.known else 0
		line.held = 0 if line.ingredient == null else held(line.ingredient.id)
		shown.append(line)
	return shown


## What an attempt with the mixture as it stands would cost, and what it could make.
func preview() -> Preview:
	var shown: Preview = Preview.new()
	shown.recipe = recipe
	shown.fee = Crafting.fee_of(library.rules, catalogue, mixture)
	shown.refusal = Crafting.refusal(
		library.rules, catalogue, mixture, Crafting.stock_of(satchel, stash), stash
	)
	if recipe == null:
		return shown
	shown.rarities = recipe.rarity_chances()
	shown.matches_recipe = _matches_what_is_known()
	if shown.matches_recipe:
		shown.chance = Crafting.chance_of(library.rules, knowledge(recipe))
	return shown


## Whether the mixture agrees with every known line of the chosen recipe and has as many
## lines as the recipe: all that can be checked without knowing the rest.
func _matches_what_is_known() -> bool:
	if mixture.size() != recipe.lines.size():
		return false
	var known: Array[bool] = Crafting.known_lines(recipe, knowledge(recipe))
	for index in recipe.lines.size():
		var line: RecipeLine = recipe.lines[index]
		if known[index] and int(mixture.get(line.ingredient.id, 0)) != line.quantity:
			return false
	return true


static func _rarer_first(a: RecipeDefinition, b: RecipeDefinition) -> bool:
	if a.tier != b.tier:
		return a.tier > b.tier
	return a.title < b.title
