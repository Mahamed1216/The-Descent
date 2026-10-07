class_name UsernameChoice
extends RefCounted
## Choosing the name other players see (decision 0052), from the game's side.
##
## The player types a name, and the game checks its shape as they type, so the plain mistakes
## show at once. The server decides everything else: whether the name is taken, held for its
## last owner, reserved or offensive, and whether a change comes too soon. What each answer means
## is in [method take_saved], which tests drive with answers of their own.

## Emitted whenever the stage or the words change.
signal changed

enum Stage { IDLE, TYPING, SAVING, DONE }

## The shortest and longest a name may be.
const LEAST: int = 3
const MOST: int = 16

## What each refusal means to the player.
const WORDS: Dictionary = {
	"bad_shape": "Use 3 to 16 letters, digits or underscores, starting with a letter.",
	"reserved": "That name is kept for the game's own people. Choose another.",
	"offensive": "That name is not allowed. Choose another.",
	"looks_like_address": "A name may not look like a wallet address.",
	"taken": "Somebody already has that name.",
	"recently_used": "That name was somebody's lately, and is held for them for 30 days.",
	"too_soon": "A name can change once every 30 days.",
	"unreachable": "The vault did not answer. Try again in a moment.",
}

const LETTERS: String = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
const DIGITS: String = "0123456789"

var stage: int = Stage.IDLE
## The name as typed so far.
var typed: String = ""
## What to tell the player now: a refusal, or that the name is saved.
var words: String = ""
## The name the account has, once known; empty when it has none.
var current: String = ""


## Begins choosing a name, for an account that has [param existing] or none.
func begin(existing: String) -> void:
	current = existing
	typed = ""
	words = ""
	stage = Stage.TYPING
	changed.emit()


## Types [param letter] onto the name: a letter first, then letters, digits or underscores.
func type_letter(letter: String) -> void:
	if stage != Stage.TYPING or letter.length() != 1 or typed.length() >= MOST:
		return
	var allowed: bool = LETTERS.contains(letter)
	if not typed.is_empty():
		allowed = allowed or DIGITS.contains(letter) or letter == "_"
	if not allowed:
		return
	typed += letter
	words = ""
	changed.emit()


## Takes the last letter off the name.
func erase() -> void:
	if stage != Stage.TYPING or typed.is_empty():
		return
	typed = typed.substr(0, typed.length() - 1)
	changed.emit()


## Why the name typed cannot be sent yet, or empty when it can.
func problem() -> String:
	if typed.length() < LEAST:
		return "A name needs at least %d letters." % LEAST
	if typed == current:
		return "That is already your name."
	return ""


## Sends the name to the server. Whether it was saved.
func save() -> bool:
	if stage != Stage.TYPING:
		return false
	var said: String = problem()
	if not said.is_empty():
		words = said
		changed.emit()
		return false
	stage = Stage.SAVING
	changed.emit()
	var answer: GameApi.Response = await GameApi.post("/v1/account/username", {"username": typed})
	return take_saved(answer.status, answer.body)


## Takes the server's answer to saving the name. Whether it was saved.
func take_saved(answer_status: int, body: Dictionary) -> bool:
	if answer_status == 200 and body.has("username"):
		current = str(body.get("username", ""))
		words = "Saved. Other players will see you as %s." % current
		stage = Stage.DONE
		changed.emit()
		return true
	var code: String = "unreachable" if answer_status == 0 else str(body.get("error", ""))
	words = str(WORDS.get(code, "Something went wrong. Try again."))
	var until: Variant = body.get("until", null)
	if code == "too_soon" and until is String:
		words += " The next change is open on %s UTC." % VaultMoney.when(str(until))
	stage = Stage.TYPING
	changed.emit()
	return false


## Leaves choosing a name, with nothing sent.
func back_out() -> void:
	if stage == Stage.TYPING or stage == Stage.DONE:
		stage = Stage.IDLE
		words = ""
		changed.emit()
