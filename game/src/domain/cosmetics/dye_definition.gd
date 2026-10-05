class_name DyeDefinition
extends Resource
## One dye: a colour a piece of gear can be worn in. Cosmetic only, and never anything else: a
## dye changes how an item looks and nothing about what it does. Decision 0040.

## Stable identifier, saved on the item it colours. Must not change once it ships.
@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""

## The colour it multiplies an item's picture and model by.
@export var colour: Color = Color.WHITE

## How rare the dye is, for how it is shown and what it costs.
@export_range(1, 9, 1) var rarity: int = 1

## What applying it costs, in coin.
@export_range(1, 100000, 1) var price: int = 40


func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"" or display_name.is_empty():
		problems.append("a dye needs an id and a name")
	if colour.a < 1.0:
		problems.append("%s: a dye is opaque" % id)
	return problems
