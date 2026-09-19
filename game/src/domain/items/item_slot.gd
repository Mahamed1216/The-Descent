class_name ItemSlot
extends RefCounted
## Where an item can be worn or held.
##
## Six armour slots rather than three, because armour set bonuses tier at two,
## four and six pieces. The design bible requires a hybrid wearing two Knight,
## two Assassin and two Ranger pieces to have a legitimate purpose, and that is
## only true if six pieces can be worn and each pair earns something.
##
## Slots are returned as plain integers holding a [enum Slot] value. GDScript
## cannot use a class's own enum as a type annotation inside that same class.

## Slots are persisted as their integer values in save files, so this enum may
## only ever be appended to. Reordering it would move every saved helmet onto
## somebody's feet and every torch into their chest.
enum Slot { WEAPON, OFFHAND, HEAD, CHEST, HANDS, LEGS, FEET, BACK, ACCESSORY, LIGHT }

## Names matching [enum Slot], for the interface and for test failures.
const NAMES: Array[String] = [
	"weapon",
	"offhand",
	"head",
	"chest",
	"hands",
	"legs",
	"feet",
	"back",
	"accessory",
	"light",
]

## The six slots that count towards an armour set.
const ARMOUR: Array[int] = [Slot.HEAD, Slot.CHEST, Slot.HANDS, Slot.LEGS, Slot.FEET, Slot.BACK]


## Readable name for [param slot].
static func to_name(slot: int) -> String:
	if slot < 0 or slot >= NAMES.size():
		return "unknown"
	return NAMES[slot]


## Whether [param slot] contributes to a set bonus.
static func is_armour(slot: int) -> bool:
	return ARMOUR.has(slot)


## Every slot, in declaration order. Fixed so iteration stays reproducible.
static func all() -> Array[int]:
	var slots: Array[int] = []
	for index in NAMES.size():
		slots.append(index)
	return slots
