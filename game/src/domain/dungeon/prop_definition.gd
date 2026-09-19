class_name PropDefinition
extends Resource
## One kind of furniture or dressing: a sarcophagus, a statue, a banner.
##
## What it looks like is [PropPainter]'s, looked up by [member id]. What it does in
## the world is here: the ground it takes up, and whether it hangs on a wall.
##
## A prop never blocks light or sight. Only walls and shut doors hide a room; a
## sarcophagus a player can see over is not somewhere a creature can hide behind
## without being in the dark.

## Matches a kind in [constant PropPainter.LAYOUT].
@export var id: StringName = &""

## Ground the prop stands on and nothing may walk through, relative to its anchor
## at the bottom centre. An empty rectangle is dressing that blocks nothing.
@export var footprint: Rect2 = Rect2()

## Hung on a wall's face rather than stood on the floor. Its anchor lies inside the
## wall it hangs from.
@export var mounted: bool = false


## Whether anything is stopped by it.
func blocks_movement() -> bool:
	return footprint.has_area()


## Problems that would make this definition unusable.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("prop has no id")
	elif not PropPainter.LAYOUT.has(id):
		problems.append("prop %s has no painted art" % id)
	if mounted and blocks_movement():
		problems.append("prop %s hangs on a wall but claims floor to stand on" % id)
	return problems
