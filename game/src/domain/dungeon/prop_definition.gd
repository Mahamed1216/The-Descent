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

## What opening or breaking it gives up. Null for dressing that holds nothing,
## which is almost every prop: a sarcophagus is not a chest.
@export var loot_table: LootTable

## How much of a beating it takes before it breaks, in the damage the blows would
## have done. Zero for something no blade breaks.
@export_range(0.0, 500.0, 0.5) var toughness: float = 0.0

## The painted kind shown once it has been opened or broken, so a floor can be read
## at a glance for what has already been gone through.
@export var spent_art: StringName = &""

## What the prompt calls it: "crate", "barrel".
@export var noun: String = ""

## What the prompt says is done to it: a crate is opened, a tomb is searched.
@export var verb: String = "Open"

## Candles a player can light with the flame they carry, and snuff again.
@export var lightable: bool = false

## Where its flames burn once lit, relative to its anchor, in pixels.
@export var flames: Array[Vector2] = []

## How far its light reaches once lit, in pixels.
@export_range(0.0, 800.0, 1.0) var light_radius: float = 0.0


## Whether it holds anything to take, and so can be opened.
func holds_loot() -> bool:
	return loot_table != null


## Whether a blow can break it.
func is_breakable() -> bool:
	return toughness > 0.0


## Whether anything is stopped by it.
func blocks_movement() -> bool:
	return footprint.has_area()


## How high its flames burn over its anchor, in the art's pixels: the mean of their
## heights. Nought for a prop with no flames.
func flame_height() -> float:
	if flames.is_empty():
		return 0.0
	var total: float = 0.0
	for flame in flames:
		total -= flame.y
	return total / float(flames.size())


## Problems that would make this definition unusable.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("prop has no id")
	elif not PropPainter.LAYOUT.has(id):
		problems.append("prop %s has no painted art" % id)
	if mounted and blocks_movement():
		problems.append("prop %s hangs on a wall but claims floor to stand on" % id)
	if holds_loot() and not PropPainter.LAYOUT.has(spent_art):
		problems.append("prop %s can be emptied but has no painted art for empty" % id)
	if holds_loot() and noun == "":
		problems.append("prop %s can be opened but has no name to prompt with" % id)
	if is_breakable() and not blocks_movement():
		# A blow lands on a body, and a prop with no footprint has none.
		problems.append("prop %s can be broken but has nothing to hit" % id)
	if lightable and (flames.is_empty() or light_radius <= 0.0):
		problems.append("prop %s can be lit but has no flames or no reach" % id)
	if lightable and noun == "":
		problems.append("prop %s can be lit but has no name to prompt with" % id)
	if lightable and holds_loot():
		problems.append("prop %s cannot be both lit and searched" % id)
	return problems
