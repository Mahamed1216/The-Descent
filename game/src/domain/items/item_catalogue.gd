class_name ItemCatalogue
extends Resource
## The registry that makes a saved item loadable again.
##
## A save stores ids, never resolved values, so a balance change re-derives old
## items correctly instead of freezing yesterday's numbers into a stash. That
## only works if an id can be turned back into the resource it names, which is
## what this is for.
##
## Phase 6 persists the stash; the catalogue exists now because the save shape
## it implies cannot be retrofitted later.

@export var definitions: Array[ItemDefinition] = []
@export var affixes: Array[AffixDefinition] = []

## The recipes, whose books and torn pages are items made from them rather than authored here.
## Asked for any id this catalogue does not hold itself. Decision 0039.
@export var library: RecipeLibrary

## What a floor hides: the rare, decided by the floor rather than by each source. Decision 0042.
@export var treasure: TreasureTable


## The base item called [param id], or [code]null[/code].
func find_definition(id: StringName) -> ItemDefinition:
	for definition in definitions:
		if definition != null and definition.id == id:
			return definition
	return null if library == null else library.find_item(id)


## Every item there is: those authored here, then every recipe book and torn page.
func all_definitions() -> Array[ItemDefinition]:
	var everything: Array[ItemDefinition] = definitions.duplicate()
	if library != null:
		everything.append_array(library.item_definitions())
	return everything


## Every reagent, for the loot roller, which picks one by where and how deep a source is.
func reagents() -> Array[ReagentItem]:
	var found: Array[ReagentItem] = []
	for definition in definitions:
		if definition is ReagentItem:
			found.append(definition as ReagentItem)
	return found


## The affix called [param id], or [code]null[/code].
func find_affix(id: StringName) -> AffixDefinition:
	for affix in affixes:
		if affix != null and affix.id == id:
			return affix
	return null


## Problems across everything registered, so a content mistake is a failing test
## rather than a surprise on floor four.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var seen: Dictionary = {}

	for definition in definitions:
		if definition == null:
			problems.append("null entry in definitions")
			continue
		if seen.has(definition.id):
			problems.append("duplicate item id '%s'" % definition.id)
		seen[definition.id] = true
		problems.append_array(definition.describe_problems())

	if library != null:
		problems.append_array(library.describe_problems())
		for made in library.item_definitions():
			if seen.has(made.id):
				problems.append("recipe item '%s' shares an id with an item" % made.id)
			problems.append_array(made.describe_problems())

	var affix_ids: Dictionary = {}
	for affix in affixes:
		if affix == null:
			problems.append("null entry in affixes")
			continue
		if affix_ids.has(affix.id):
			problems.append("duplicate affix id '%s'" % affix.id)
		affix_ids[affix.id] = true
		problems.append_array(affix.describe_problems())

	return problems
