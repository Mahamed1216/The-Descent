class_name ClassDefinition
extends Resource
## A kind of delver, chosen when a character is made: how much its body takes, carries and
## channels, and the kit it is given once.
##
## The owner's decision of 28 October 2026 (decision 0069): a class sets a body's base numbers as
## well as its first kit, and gear still adds to them. The numbers are fixed. There are no levels
## and nothing to spend points on, so a class is a choice made once per character and never a
## ladder to climb. What a delver can *do* is still its gear's: a bow shoots, a focus casts.

## Stable identity, stored with every character and sent to the server.
@export var id: StringName = &""

@export var display_name: String = ""

## One line on what the class is for, shown when choosing.
@export_multiline var description: String = ""

## Health the body can take before gear: every delver had 130 before classes.
@export_range(1.0, 1000.0, 1.0) var health: float = 130.0

## Stamina before gear: every delver had 100 before classes.
@export_range(1.0, 1000.0, 1.0) var stamina: float = 100.0

## Mana before gear, which a focus spends (13c): every class has some.
@export_range(0.0, 1000.0, 1.0) var mana: float = 0.0

## How fast the body moves before armour and load, as a share of the delver's pace.
@export_range(0.5, 1.5, 0.01) var move_multiplier: float = 1.0

## How much the body carries before armour adds to it, in kilograms: 22 before classes.
@export_range(1.0, 100.0, 0.5) var carry_capacity: float = 22.0

## What a new character of this class is given, once. Each is made worn and bound to the
## character; see [ClassKit].
@export var kit: Array[ItemDefinition] = []

## The arrows the kit holds besides, and how many: packed into as few bundles as they fit, so
## thirty is a bundle of twenty and one of ten. Nothing for a class without a bow. Decision 0070.
@export var ammo: AmmoItem = null
@export_range(0, 200, 1) var ammo_count: int = 0

## Whether a character can be made of it yet. The Ranger and the Mystic are listed before their
## bow and focus exist, so a player sees what is coming.
@export var playable: bool = true


## What is wrong with this class as authored, for the catalogue test.
func describe_problems() -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	if id == &"":
		problems.append("a class has no id")
	if display_name.is_empty():
		problems.append("%s: no display name" % id)
	if playable and kit.is_empty():
		problems.append("%s: a playable class with no kit" % id)
	for item in kit:
		if item == null:
			problems.append("%s: a kit item is missing" % id)
	if (ammo == null) != (ammo_count <= 0):
		problems.append("%s: arrows in the kit need both a kind and a count" % id)
	return problems
