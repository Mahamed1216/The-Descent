class_name RecipeBookItem
extends ItemDefinition
## A recipe book: the whole of a recipe, and the method. Decision 0039.
##
## Held in the stash, it makes its recipe certain at the crucible, and it is never used up:
## the book is a thing to own, keep or sell, not a single use. The rarer ones exist in a fixed
## number of copies, numbered as they are minted. Made by [RecipeLibrary] from the recipe, so
## the recipe is the one place what a book says is written down.

## The recipe it holds.
var recipe: RecipeDefinition = null


func is_wearable() -> bool:
	return false


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if recipe == null:
		problems.append("%s: a recipe book holds no recipe" % id)
	return problems
