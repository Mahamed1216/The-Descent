class_name MessageFeed
extends RefCounted
## The last few things the world told the player, each for a few seconds.
##
## Kept apart from the screen that draws it, so the rules can be tested without
## one: how long a line stays, how many are shown, and that being told the same
## thing twice brings the line back rather than stacking a second copy of it. A
## player rattling a locked door five times wants to read "locked" once.

## How long a line stays fully readable, in seconds.
const HOLD: float = 2.6

## How long it then takes to fade away, in seconds.
const FADE: float = 0.6

## How many lines are shown at once. The oldest makes room for the newest.
const CAPACITY: int = 3

var _texts: PackedStringArray = PackedStringArray()
var _ages: PackedFloat32Array = PackedFloat32Array()


## Adds [param text] as the newest line.
func push(text: String) -> void:
	if text == "":
		return
	var existing: int = _texts.find(text)
	if existing >= 0:
		_texts.remove_at(existing)
		_ages.remove_at(existing)
	_texts.append(text)
	_ages.append(0.0)
	while _texts.size() > CAPACITY:
		_texts.remove_at(0)
		_ages.remove_at(0)


## Ages every line by [param delta] seconds and drops the ones that have faded.
func tick(delta: float) -> void:
	for index in range(_ages.size() - 1, -1, -1):
		_ages[index] += delta
		if _ages[index] >= HOLD + FADE:
			_texts.remove_at(index)
			_ages.remove_at(index)


## How many lines are showing.
func size() -> int:
	return _texts.size()


func is_empty() -> bool:
	return _texts.is_empty()


## The line at [param index], oldest first.
func text_at(index: int) -> String:
	return _texts[index]


## How opaque the line at [param index] is: whole while it holds, then fading
## evenly to nothing.
func opacity_at(index: int) -> float:
	var age: float = _ages[index]
	if age <= HOLD:
		return 1.0
	return clampf(1.0 - (age - HOLD) / FADE, 0.0, 1.0)
