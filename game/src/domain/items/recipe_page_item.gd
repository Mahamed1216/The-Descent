class_name RecipePageItem
extends ItemDefinition
## A page torn from a recipe book: part of the list. Decision 0039.
##
## Each recipe is split across three pages, and each names some of what goes in, with how much
## of it. A page is never used up. Each page of a recipe held makes a craft of it likelier to
## take, but even all three are not the book: the book holds the method.

## The recipe it was torn from, and which of its pages it is, from 1.
var recipe: RecipeDefinition = null
var page: int = 1


func is_wearable() -> bool:
	return false


## The lines this page names.
func lines() -> Array[RecipeLine]:
	return [] if recipe == null else recipe.lines_on_page(page)


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = super.describe_problems()
	if recipe == null:
		problems.append("%s: a torn page was torn from nothing" % id)
	elif page < 1 or page > RecipeDefinition.PAGES:
		problems.append("%s: there is no page %d" % [id, page])
	return problems
