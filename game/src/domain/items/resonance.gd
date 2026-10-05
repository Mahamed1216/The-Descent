class_name Resonance
extends Resource
## What gear of one nature does together: wear enough pieces that share a tag, from any sets
## and any slots, and they wake a power none of them has alone. A fire sword, an ember ring
## and dragonscale are Ember three times over, and Ember three sets everything it cuts
## burning. Sets reward one armour's pieces; resonance rewards a build. See decision 0034.

## The tag it counts, such as [code]&"ember"[/code].
@export var tag: StringName = &""

## What it is called, as the tooltip says it.
@export var display_name: String = ""

## How many worn pieces carrying the tag wake it.
@export_range(2, 10, 1) var pieces_required: int = 2

## What it does once woken.
@export var ability: ItemAbility = null


## Problems that would leave it asleep for ever, or doing nothing.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if tag == &"" or display_name.is_empty():
		problems.append("a resonance has no tag or no name")
	if ability == null:
		problems.append("resonance %s does nothing" % display_name)
	else:
		problems.append_array(ability.describe_problems())
	return problems
