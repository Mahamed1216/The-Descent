class_name RecipeDefinition
extends Resource
## What the crucible can make, and exactly what it takes: the right ingredients, in the right
## quantity, and nothing else. Decision 0039.
##
## A recipe is known three ways. Its book holds all of it and the method, so a craft from the
## book always takes. Its three torn pages each hold part of the list, and each page held makes
## a craft likelier to take. Knowing nothing, a mixture that happens to be exactly right can
## still take, now and then. The book and the pages are items made from this, by
## [RecipeLibrary]; the recipe is the one place their content lives.

## How many torn pages a recipe is split across.
const PAGES: int = 3

## Stable identifier, recorded in saves and on the server. Must not change once it ships.
@export var id: StringName = &""

## What the book is called, and how a page names it.
@export var title: String = ""

## A line of lore for the book.
@export_multiline var description: String = ""

## The book's rarity: how rare the recipe is to find, and how good what it makes tends to be.
@export_range(1, 9, 1) var tier: int = 1

## What goes in. Every line, and only these lines, in exactly these quantities.
@export var lines: Array[RecipeLine] = []

## What comes out, and how many of it.
@export var outcome: ItemDefinition
@export_range(1, 9, 1) var outcome_count: int = 1

## For an outcome that is worn: the rarities it can come out at, and how likely each is. Read
## together, index by index. Ignored for a draught or a key, which has no rarity to roll.
@export var chance_rarities: PackedInt32Array = PackedInt32Array()
@export var chance_weights: PackedFloat32Array = PackedFloat32Array()

## Where its book and pages are found: the floors, both ends included (0 for no deepest
## floor), and how likely it is against the other recipes found there.
@export_range(1, 100, 1) var min_depth: int = 1
@export_range(0, 100, 1) var max_depth: int = 0
@export_range(0.0, 100.0, 0.01) var find_weight: float = 1.0

## The most copies of its book that will ever exist, and of each of its pages. 0 is no limit:
## a basic recipe can be found forever. Held by the server, which mints every copy online.
@export_range(0, 100000, 1) var book_cap: int = 0
@export_range(0, 300000, 1) var page_cap: int = 0

## The most of its outcome that will ever be made, by anyone. 0 is no limit. The one recipe
## for a thing of which there is only one says 1.
@export_range(0, 100000, 1) var outcome_cap: int = 0


## The id of its book.
func book_id() -> StringName:
	return StringName("book_%s" % id)


## The id of torn page [param page], from 1.
func page_id(page: int) -> StringName:
	return StringName("page_%s_%d" % [id, page])


## What it takes, as ingredient id to quantity.
func mixture() -> Dictionary:
	var wanted: Dictionary = {}
	for line in lines:
		if line != null and line.ingredient != null:
			wanted[line.ingredient.id] = int(wanted.get(line.ingredient.id, 0)) + line.quantity
	return wanted


## Which page line [param index] is written on, from 1.
static func page_of_line(index: int) -> int:
	return index % PAGES + 1


## The lines written on page [param page].
func lines_on_page(page: int) -> Array[RecipeLine]:
	var written: Array[RecipeLine] = []
	for index in lines.size():
		if page_of_line(index) == page:
			written.append(lines[index])
	return written


## Whether its book and pages turn up at [param depth].
func found_at(depth: int) -> bool:
	return depth >= min_depth and (max_depth == 0 or depth <= max_depth)


## Whether what it makes is worn, and so has a rarity to roll.
func rolls_rarity() -> bool:
	return outcome != null and outcome.is_wearable() and not outcome.unique


## The rarities what it makes can come out at, with each one's share from 0 to 1, rarest last.
## A thing of which there is one is always Named Unique; a draught is always what it is.
func rarity_chances() -> Array[Vector2]:
	var chances: Array[Vector2] = []
	if outcome == null:
		return chances
	if outcome.unique:
		chances.append(Vector2(ItemRarity.Tier.NAMED_UNIQUE, 1.0))
		return chances
	if not outcome.is_wearable():
		var plain: int = outcome.fixed_rarity if outcome.fixed_rarity >= 0 else 1
		chances.append(Vector2(plain, 1.0))
		return chances
	var total: float = 0.0
	for weight in chance_weights:
		total += maxf(0.0, weight)
	for index in mini(chance_rarities.size(), chance_weights.size()):
		if total > 0.0 and chance_weights[index] > 0.0:
			chances.append(Vector2(chance_rarities[index], chance_weights[index] / total))
	chances.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	return chances


## Rolls the rarity what it makes comes out at.
func roll_rarity(rng: DeterministicRng) -> int:
	var chances: Array[Vector2] = rarity_chances()
	if chances.is_empty():
		return ItemRarity.Tier.COMMON
	var roll: float = rng.next_float(0.0, 1.0)
	for chance in chances:
		roll -= chance.y
		if roll <= 0.0:
			return int(chance.x)
	return int(chances[chances.size() - 1].x)


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var name: String = String(id)
	if id == &"" or title.is_empty():
		problems.append("a recipe needs an id and a title")
	if outcome == null:
		problems.append("%s makes nothing" % name)
	if lines.size() < PAGES:
		problems.append("%s has fewer lines than it has pages" % name)
	var seen: Dictionary = {}
	for line in lines:
		if line == null or line.ingredient == null:
			problems.append("%s has a line with nothing in it" % name)
			continue
		if seen.has(line.ingredient.id):
			problems.append("%s names %s twice" % [name, line.ingredient.id])
		seen[line.ingredient.id] = true
		if not (line.ingredient is ReagentItem or line.ingredient is TrophyItem):
			problems.append(
				"%s: %s is not something the crucible takes" % [name, line.ingredient.id]
			)
	if rolls_rarity() and rarity_chances().is_empty():
		problems.append("%s makes something worn but gives it no rarity to come out at" % name)
	if max_depth != 0 and max_depth < min_depth:
		problems.append("%s: its deepest floor is above its shallowest" % name)
	if find_weight <= 0.0:
		problems.append("%s can never be found" % name)
	if outcome != null and outcome.unique and outcome_cap != 1:
		problems.append("%s makes a thing of which there is one, and must cap it at one" % name)
	return problems
