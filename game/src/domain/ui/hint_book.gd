class_name HintBook
extends RefCounted
## The first lessons of the dark, each told once, at the moment it first matters (decision 0060).
##
## Plain rules, kept apart from the floor that notices those moments ([HintWatch]) and the hud
## that draws the words, so they can be tested without either: which hints there are and what they
## say, which have been told, which wait their turn, and how long the one showing has left.
##
## A hint is told by being shown. One offered while another is showing waits its turn, and one
## that never reaches the screen has not been told, so it comes again the next time its moment
## does. A hint stays until the player does what it says, or for [constant SHOWN_FOR] seconds,
## and never for less than [constant AT_LEAST], so one done at once can still be read.
##
## Nothing here knows what is on the floor. Which moment has come is for whatever offers a hint to
## decide, and the darkness rule binds it: a hint follows only from what the player is shown or
## hears, never from what exists.

## Emitted when [param id] is first shown, and so told, to be remembered.
signal told(id: StringName)

## The hints, one for each first lesson.
const TORCH: StringName = &"torch"
const DOORS: StringName = &"doors"
const STAMINA: StringName = &"stamina"
const CREATURE: StringName = &"creature"
const SEARCH: StringName = &"search"
const PACK: StringName = &"pack"
const DRAUGHT: StringName = &"draught"
const STAIRS: StringName = &"stairs"
const GATE: StringName = &"gate"
const DEATH: StringName = &"death"

## Every hint, in the order a first descent tends to meet them.
const ALL: Array[StringName] = [
	TORCH, DOORS, STAMINA, CREATURE, SEARCH, PACK, DRAUGHT, STAIRS, GATE, DEATH
]

## What each hint says, a line at a time. A word in braces is an action, written as the key or
## button it is on now, so a rebound key is never named wrong. Placeholders the owner may reword.
const WORDS: Dictionary = {
	TORCH:
	[
		"Your torch is all the light you have. {torch_toggle} lights or douses it.",
		"What it does not light, you cannot see. Lit, it shows you too.",
	],
	DOORS:
	[
		"{interact} opens and shuts doors. A shut door hides the room beyond,",
		"and hides you from whatever is in it.",
	],
	STAMINA:
	[
		"Hold {sprint} to run and {dodge} to dodge. Both spend wind,",
		"and so does every swing. Stop spending it and it comes back.",
	],
	CREATURE:
	[
		"A creature. {attack} strikes; hold {block} to guard.",
		"{dodge} dodges a blow. It hunts what it sees and what it hears.",
	],
	SEARCH: ["{interact} searches chests, urns and bodies, and picks things up."],
	PACK:
	[
		"What you take goes in your pack: {inventory} opens it. The heavier it is,",
		"the slower you go, and only what you carry out is yours.",
	],
	DRAUGHT: ["Hurt. {drink} drinks a healing draught, if you carry one."],
	STAIRS:
	[
		"Stairs down. Deeper floors hold better finds and worse things,",
		"and everything you carry goes down with you, still at risk.",
	],
	GATE:
	[
		"A way out. Go through it with {interact} and all you carry is yours,",
		"safe in the stash at the camp. Die before then, and it is lost.",
	],
	DEATH:
	[
		"Dead. What you carried down is lost, but for the safe box,",
		"and what you bound or insured. Your stash at the camp is safe.",
	],
}

## How long a hint stays while what it says waits to be done, in seconds.
const SHOWN_FOR: float = 10.0
## How long a hint stays at the least, though the player does what it says at once.
const AT_LEAST: float = 3.0
## How long a hint takes to come in, and to go.
const FADE_IN: float = 0.25
const FADE_OUT: float = 0.6

## An action in braces, in a hint's words.
const ACTION: String = "\\{([a-z0-9_]+)\\}"

## Whether hints are told at all.
var enabled: bool = true

var _told: Array[StringName] = []
var _waiting: Array[StringName] = []
## Hints whose lesson was done before their turn came: shown, but only long enough to read.
var _done_early: Array[StringName] = []
var _showing: StringName = &""
var _age: float = 0.0
var _until: float = SHOWN_FOR


## A book that has already told [param told_before], and tells nothing while [param on] is false.
func _init(told_before: Array[StringName] = [], on: bool = true) -> void:
	for id in told_before:
		if WORDS.has(id) and not _told.has(id):
			_told.append(id)
	enabled = on


## Offers [param id], its moment having come. It waits its turn behind any hint showing, or with
## [param at_once], as for a death, takes the place of the one showing, which has been told.
## Returns whether it will be shown: not if it has been told, is unknown, or hints are off.
func offer(id: StringName, at_once: bool = false) -> bool:
	if not enabled or not WORDS.has(id) or _told.has(id):
		return false
	if at_once:
		_waiting.erase(id)
		_waiting.push_front(id)
		_showing = &""
	elif not _waiting.has(id):
		_waiting.append(id)
	return true


## The player has done what [param id] says: showing, it goes once it has been read; waiting, it
## will be shown only long enough to read.
func done(id: StringName) -> void:
	if id == _showing:
		_until = minf(_until, maxf(_age + FADE_OUT, AT_LEAST))
	elif _waiting.has(id) and not _done_early.has(id):
		_done_early.append(id)


## Moves time on by [param delta] seconds: the hint showing ages and goes when its time is up, and
## the next waiting takes its place. Only called while the hint can be seen, so a hint is never
## told to a screen covered by something else.
func tick(delta: float) -> void:
	if _showing != &"":
		_age += delta
		if _age < _until:
			return
		_showing = &""
	_show_next()


## The hint showing, or nothing.
func showing() -> StringName:
	return _showing


## How much of the hint showing can be seen, from nothing to whole: it comes in and goes softly.
func opacity() -> float:
	if _showing == &"":
		return 0.0
	var coming: float = _age / FADE_IN
	var going: float = (_until - _age) / FADE_OUT
	return clampf(minf(coming, going), 0.0, 1.0)


## Whether [param id] has been told.
func is_told(id: StringName) -> bool:
	return _told.has(id)


## The hints waiting their turn, first first.
func waiting() -> Array[StringName]:
	return _waiting.duplicate()


## The words of [param id], a line at a time, with each action written as [param key_of] names
## its key, in square brackets: [code]key_of.call(action) -> String[/code].
static func words(id: StringName, key_of: Callable) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var action: RegEx = RegEx.create_from_string(ACTION)
	for line: String in WORDS.get(id, []):
		var written: String = line
		for found in action.search_all(line):
			var key: String = str(key_of.call(StringName(found.get_string(1))))
			written = written.replace(found.get_string(), "[%s]" % (key if key != "" else "?"))
		lines.append(written)
	return lines


func _show_next() -> void:
	if _waiting.is_empty():
		return
	_showing = _waiting.pop_front()
	_age = 0.0
	_until = SHOWN_FOR
	if _done_early.has(_showing):
		_done_early.erase(_showing)
		_until = AT_LEAST
	_told.append(_showing)
	told.emit(_showing)
