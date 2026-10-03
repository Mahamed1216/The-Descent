class_name Curse
extends RefCounted
## A curse laid on a body by the things of the Void: a hollow witch's hex, a sigil stepped on.
##
## While it lasts the body is frail: every blow that lands on it lands harder. It wears off on
## its own, slowly, and nothing but blessed water lifts it sooner; a healing draught closes
## wounds and does nothing for a curse. A second curse while one lasts makes it last longer,
## never stronger: a curse is a condition, not a stack of them.

## Emitted when a body that was clean is cursed, and when the curse lifts.
signal changed(cursed: bool)

## How much harder every blow lands on a cursed body, as a share of the blow.
const FRAILTY: float = 0.35

## The longest a curse can be made to last, in seconds.
const LONGEST: float = 60.0

var _left: float = 0.0


## Lays a curse for [param seconds], or adds them to one already laid.
func lay(seconds: float) -> void:
	if seconds <= 0.0:
		return
	var was: bool = is_cursed()
	_left = minf(LONGEST, _left + seconds)
	if not was:
		changed.emit(true)


## Lets the curse wear off by [param delta] seconds.
func tick(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(0.0, _left - delta)
	if _left <= 0.0:
		changed.emit(false)


## Lifts the curse at once.
func lift() -> void:
	if _left <= 0.0:
		return
	_left = 0.0
	changed.emit(false)


## Whether the body is cursed now.
func is_cursed() -> bool:
	return _left > 0.0


## How long the curse has left, in seconds.
func get_left() -> float:
	return _left


## How much harder a blow lands on the body now: one when it is clean.
func damage_multiplier() -> float:
	return 1.0 + FRAILTY if is_cursed() else 1.0
