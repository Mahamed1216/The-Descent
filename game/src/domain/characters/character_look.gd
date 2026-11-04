class_name CharacterLook
extends RefCounted
## How a character looks: the colours of its cloth, its leather, its metal and its skin, each one
## of a fixed list, or its body's own. Decision 0072.
##
## The owner chose a generated body for each class with colours over it and looks saved by name
## (decision 0069). A colour is a choice from a fixed list, never a free value: the server keeps
## a look as four small numbers and refuses any outside the lists, so nobody can be drawn in a
## colour the game does not offer. Nought is always the body's own colour, unchanged.
##
## Each body has a mask made from its own texture saying which of it is cloth, leather, metal and
## skin; the 3D view tints each part by its choice, keeping the light and shade painted on it.

## The parts a look colours, in the order they are kept.
const PARTS: Array[StringName] = [&"cloth", &"leather", &"metal", &"skin"]

## Each part's colours after its own, which is nought. Kept short and earthy, as the bible's
## palette is: a dungeon has no bright dyes.
const CLOTH: Array[Color] = [
	Color("#7a2020"),
	Color("#2f4a2a"),
	Color("#24365a"),
	Color("#8a6a2a"),
	Color("#b8ae98"),
	Color("#2a2a2e"),
	Color("#4a2a48"),
	Color("#8a4a2a"),
]
const LEATHER: Array[Color] = [
	Color("#8a6440"), Color("#3e2a1c"), Color("#1e1a18"), Color("#4e1e1a"), Color("#5a5650")
]
const METAL: Array[Color] = [Color("#b8bcc4"), Color("#3a3a40"), Color("#9a7038"), Color("#c8a050")]
const SKIN: Array[Color] = [
	Color("#e8c8b0"),
	Color("#d8b090"),
	Color("#b08860"),
	Color("#9a6a48"),
	Color("#6e4a30"),
	Color("#4a3020")
]

## The names a player is shown for each colour, in the same order, after "Own".
const CLOTH_NAMES: PackedStringArray = [
	"Crimson", "Moss", "Woad", "Ochre", "Bone", "Soot", "Plum", "Rust"
]
const LEATHER_NAMES: PackedStringArray = ["Tan", "Umber", "Black", "Oxblood", "Ash"]
const METAL_NAMES: PackedStringArray = ["Bright", "Blackened", "Bronze", "Gilt"]
const SKIN_NAMES: PackedStringArray = ["Pale", "Fair", "Olive", "Tan", "Brown", "Dark"]

## The most looks an account keeps, and the longest name one is kept under.
const MOST_SAVED: int = 5
const LONGEST_NAME: int = 24

## The choice for each part: nought for the body's own colour, else one more than its place in the
## part's list.
var cloth: int = 0
var leather: int = 0
var metal: int = 0
var skin: int = 0


## How many choices [param part] has, its own colour among them.
static func choices(part: StringName) -> int:
	return _list(part).size() + 1


## What choice [param index] of [param part] is called.
static func name_of(part: StringName, index: int) -> String:
	var names: PackedStringArray = _names(part)
	if index <= 0 or index > names.size():
		return "Own"
	return names[index - 1]


## The choice for [param part].
func get_choice(part: StringName) -> int:
	match part:
		&"cloth":
			return cloth
		&"leather":
			return leather
		&"metal":
			return metal
		&"skin":
			return skin
	return 0


## Chooses [param index] for [param part], wrapping round its choices.
func set_choice(part: StringName, index: int) -> void:
	var held: int = posmod(index, choices(part))
	match part:
		&"cloth":
			cloth = held
		&"leather":
			leather = held
		&"metal":
			metal = held
		&"skin":
			skin = held


## Each part's colour as the 3D view tints it, in [constant PARTS] order: its colour, with an
## alpha of one, or clear for the body's own.
func colours() -> Array[Color]:
	var found: Array[Color] = []
	for part in PARTS:
		var index: int = get_choice(part)
		var listed: Array[Color] = _list(part)
		found.append(
			listed[index - 1] if index > 0 and index <= listed.size() else Color(0, 0, 0, 0)
		)
	return found


## Whether every part is its body's own.
func is_own() -> bool:
	return cloth == 0 and leather == 0 and metal == 0 and skin == 0


func duplicate_look() -> CharacterLook:
	return CharacterLook.from_dictionary(to_dictionary())


## As saved and sent to the server: four small numbers.
func to_dictionary() -> Dictionary:
	return {"cloth": cloth, "leather": leather, "metal": metal, "skin": skin}


## A look from what was saved or sent, each choice held to its list: an unknown or out of range
## one is the body's own, never refused whole.
static func from_dictionary(data: Variant) -> CharacterLook:
	var look: CharacterLook = CharacterLook.new()
	if not data is Dictionary:
		return look
	for part in PARTS:
		var value: Variant = (data as Dictionary).get(String(part), 0)
		var index: int = int(value) if (value is int or value is float) else 0
		look.set_choice(part, index if index >= 0 and index < choices(part) else 0)
	return look


## Whether [param data] is a look the server would keep: every part a whole number on its list,
## and nothing else in it.
static func is_valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key: Variant in (data as Dictionary).keys():
		if not PARTS.has(StringName(str(key))):
			return false
	for part in PARTS:
		var value: Variant = (data as Dictionary).get(String(part), 0)
		if not (value is int or (value is float and floorf(value) == value)):
			return false
		if int(value) < 0 or int(value) >= choices(part):
			return false
	return true


static func _list(part: StringName) -> Array[Color]:
	match part:
		&"cloth":
			return CLOTH
		&"leather":
			return LEATHER
		&"metal":
			return METAL
		&"skin":
			return SKIN
	return []


static func _names(part: StringName) -> PackedStringArray:
	match part:
		&"cloth":
			return CLOTH_NAMES
		&"leather":
			return LEATHER_NAMES
		&"metal":
			return METAL_NAMES
		&"skin":
			return SKIN_NAMES
	return PackedStringArray()
