class_name Character
extends RefCounted
## The delver an account is playing: a class, a look, and when it was made. Decision 0069.
##
## An account has one living character at a time. A character dies when its delver dies in a run
## (or abandons one, which counts as dying), and the next is made in the camp. Everything that
## outlives a character is the account's and lives on [PlayerProfile]: the stash, gold and coin,
## an organ fitted by surgery, the saved looks.

## The source of character identity, made once and kept.
static var _crypto: Crypto = null

## Identity: what its kit is marked with, so a kit given to one character is never mistaken for
## another's. Minted here offline; online it is the id the server issued.
var character_id: String = ""

## Which class it is, by [member ClassDefinition.id].
var class_id: StringName = &""

## When it was made, in seconds since the epoch.
var made_at: int = 0

## How it looks: the class body's colours (13d). Empty is the class's own colours.
var look: Dictionary = {}


func _init(chosen_class: StringName = &"", at: int = 0) -> void:
	class_id = chosen_class
	made_at = at
	character_id = mint_id()


## A fresh identity, from [Crypto] like an item's.
static func mint_id() -> String:
	if _crypto == null:
		_crypto = Crypto.new()
	return "chr-%s" % _crypto.generate_random_bytes(16).hex_encode()


func to_dictionary() -> Dictionary:
	return {
		"character_id": character_id,
		"class_id": String(class_id),
		"made_at": made_at,
		"look": look.duplicate(true),
	}


## Rebuilds a character from saved data, or from the server's answer. Null when the data names
## no character, or a class the [param roster] does not have: a character of a class taken out of
## the game is no character at all, and the camp asks for a new one.
static func from_dictionary(data: Dictionary, roster: ClassRoster) -> Character:
	var id: String = str(data.get("character_id", ""))
	var chosen: StringName = StringName(str(data.get("class_id", "")))
	if id.is_empty() or roster == null or roster.find(chosen) == null:
		return null
	var character: Character = Character.new(chosen, maxi(0, int(data.get("made_at", 0))))
	character.character_id = id
	var look: Variant = data.get("look", {})
	character.look = (look as Dictionary).duplicate(true) if look is Dictionary else {}
	return character
