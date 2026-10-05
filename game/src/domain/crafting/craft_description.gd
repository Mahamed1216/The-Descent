class_name CraftDescription
extends RefCounted
## The crucible's part of an item's description: what a reagent is for, what a recipe book or
## a torn page says, and that a thing was made rather than found. Decision 0039.
##
## Kept apart from [ItemDescription] so that file stays about what an item does in a fight.


## Lines for [param item] that only the crucible's things have, appended to [param lines].
static func describe_into(item: ItemInstance, lines: Array[ItemDescription.Line]) -> void:
	if item == null or item.definition == null:
		return
	var base: ItemDefinition = item.definition
	if base is ReagentItem or base is TrophyItem:
		lines.append(_line("An ingredient for the crucible", ItemDescription.Tone.GOOD))
	var book: RecipeBookItem = base as RecipeBookItem
	if book != null and book.recipe != null:
		_describe_book(book.recipe, item, lines)
	var page: RecipePageItem = base as RecipePageItem
	if page != null and page.recipe != null:
		_describe_page(page, item, lines)
	if item.provenance.crafted_from != &"":
		lines.append(_line("Made at the crucible", ItemDescription.Tone.FLAVOUR))


## What sort of thing [param base] is, for the crucible's things, or empty for anything else.
static func kind_of(base: ItemDefinition) -> String:
	if base is ReagentItem:
		return "reagent"
	if base is RecipeBookItem:
		return "recipe book"
	if base is RecipePageItem:
		return "torn page"
	return ""


## Where [param base] is kept, for the crucible's things, or empty for anything else.
static func where_it_goes(base: ItemDefinition) -> String:
	if base is ReagentItem:
		return "Kept in the satchel, not the pack"
	if base is RecipeBookItem:
		return "Kept in the stash, and never used up"
	if base is RecipePageItem:
		return "Kept in the stash, and never used up"
	return ""


static func _describe_book(
	recipe: RecipeDefinition, item: ItemInstance, lines: Array[ItemDescription.Line]
) -> void:
	lines.append(_line("Makes %s" % _outcome_name(recipe), ItemDescription.Tone.GOOD))
	lines.append(_line("Certain at the crucible", ItemDescription.Tone.GOOD))
	for line in recipe.lines:
		if line != null and line.ingredient != null:
			lines.append(_line(_ingredient(line), ItemDescription.Tone.STAT))
	_describe_copies(item, recipe.book_cap, lines)


static func _describe_page(
	page: RecipePageItem, item: ItemInstance, lines: Array[ItemDescription.Line]
) -> void:
	var recipe: RecipeDefinition = page.recipe
	lines.append(
		_line(
			"Page %d of %d of %s" % [page.page, RecipeDefinition.PAGES, recipe.title],
			ItemDescription.Tone.KIND
		)
	)
	lines.append(_line("Makes %s" % _outcome_name(recipe), ItemDescription.Tone.GOOD))
	for line in page.lines():
		if line != null and line.ingredient != null:
			lines.append(_line(_ingredient(line), ItemDescription.Tone.STAT))
	lines.append(_line("Each page held makes a craft likelier", ItemDescription.Tone.GOOD))
	_describe_copies(item, recipe.page_cap, lines)


static func _describe_copies(
	item: ItemInstance, cap: int, lines: Array[ItemDescription.Line]
) -> void:
	if cap <= 0:
		return
	if item.serial > 0:
		lines.append(_line("Copy %d of %d" % [item.serial, cap], ItemDescription.Tone.FLAVOUR))
	else:
		lines.append(_line("One of %d copies" % cap, ItemDescription.Tone.FLAVOUR))


static func _outcome_name(recipe: RecipeDefinition) -> String:
	if recipe.outcome == null:
		return "nothing"
	if recipe.outcome_count > 1:
		return "%d %s" % [recipe.outcome_count, recipe.outcome.display_name]
	return recipe.outcome.display_name


static func _ingredient(line: RecipeLine) -> String:
	return "%s x%d" % [line.ingredient.display_name, line.quantity]


static func _line(text: String, tone: ItemDescription.Tone) -> ItemDescription.Line:
	return ItemDescription.Line.new(text, tone)
