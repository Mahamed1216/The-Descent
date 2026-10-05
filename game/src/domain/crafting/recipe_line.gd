class_name RecipeLine
extends Resource
## One line of a recipe: what goes in, and how much of it. Decision 0039.

## A reagent from the satchel or a trophy from the stash.
@export var ingredient: ItemDefinition

@export_range(1, 9, 1) var quantity: int = 1
