class_name CraftingRules
extends Resource
## The crucible's numbers, kept as data so changing one is not a code change. Decision 0039.
##
## Every price here is a placeholder until the economy simulation (E5) and the owner set the
## numbers. The fee is paid in tokens and burnt, as the owner decided (decision 0038).

## Paid on every attempt, whatever goes in.
@export_range(0, 100000, 1) var fee_base: int = 25

## Paid per unit of an ingredient, by the ingredient's rarity, Worn first.
@export var fee_per_rarity: PackedInt32Array = PackedInt32Array(
	[0, 5, 12, 30, 75, 180, 450, 1000, 2250, 5000]
)

## How likely an exactly right mixture is to take with no book and no page of it.
@export_range(0.0, 1.0, 0.01) var chance_unknown: float = 0.25

## How much likelier each torn page of it held makes it. A book makes it certain.
@export_range(0.0, 1.0, 0.01) var chance_per_page: float = 0.2

## The share of the fee burnt; the rest goes to the treasury. The owner said burnt.
@export_range(0.0, 1.0, 0.01) var burn_share: float = 1.0

## When a library roll finds a recipe, the chance it is the whole book rather than a page, by
## the recipe's tier, Worn first.
@export var book_share: PackedFloat32Array = PackedFloat32Array(
	[0.0, 0.4, 0.35, 0.3, 0.25, 0.2, 0.15, 0.12, 0.1, 0.08]
)

## How many different ingredients one mixture may hold, and how many of each.
@export_range(1, 9, 1) var max_lines: int = 5
@export_range(1, 99, 1) var max_quantity: int = 9

## The bands a craft's quality and affixes are rolled from, once its recipe has chosen its
## rarity: every rung up to Artifact.
@export var rarity_table: RarityTable

## The free space the stash must have before any attempt: room for the largest thing the
## crucible makes. Asked of every attempt alike, so it says nothing about what an experiment
## would have made.
@export var room: Vector2i = Vector2i(2, 3)


## What a unit of an ingredient of [param rarity] costs to put in.
func unit_fee(rarity: int) -> int:
	if rarity < 0 or rarity >= fee_per_rarity.size():
		return 0
	return fee_per_rarity[rarity]


## The chance a recipe found by a library roll at [param tier] is the whole book.
func book_share_for(tier: int) -> float:
	if tier < 0 or tier >= book_share.size():
		return 0.0
	return book_share[tier]


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if fee_per_rarity.size() != ItemRarity.NAMES.size():
		problems.append("crafting rules price every rarity, Worn to Named Unique")
	if book_share.size() != ItemRarity.NAMES.size():
		problems.append("crafting rules give a book share for every tier")
	if chance_unknown + chance_per_page * RecipeDefinition.PAGES >= 1.0:
		problems.append("every page held must still leave the book better than the pages")
	if room.x < 1 or room.y < 1:
		problems.append("crafting rules ask for room of at least one cell")
	return problems
