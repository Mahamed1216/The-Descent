class_name Snare
extends RefCounted
## Whether a body is held in a web, and how badly: walked into a web snare in the Spider
## Abyss, or bitten by a web weaver.
##
## Held, a body moves at a share of its speed and cannot dodge out, until the web gives.
## Nothing is hurt by it; what hurts is whatever was waiting for the body to stop moving.
## A second web while still held holds for whichever lasts longer, and as tightly as the
## tighter of the two, rather than adding: two webs are not a body glued to the floor.

## How much of a web's hold this body suffers: one for anyone, nought for a body that webs
## do not hold at all. Set from an installed organ; see [OrganItem].
var hold: float = 1.0

## How long the body is held for, and how much of its speed it keeps meanwhile.
var _left: float = 0.0
var _keeps: float = 1.0


## Holds the body for [param seconds], keeping [param keeps] of its speed. Whether it took.
func catch(seconds: float, keeps: float) -> bool:
	var held_for: float = seconds * maxf(0.0, hold)
	if held_for <= 0.0:
		return false
	_keeps = clampf(keeps, 0.0, 1.0) if _left <= 0.0 else minf(_keeps, keeps)
	_left = maxf(_left, held_for)
	return true


## Lets the web give a little more: [param delta] seconds on.
func tick(delta: float) -> void:
	_left = maxf(0.0, _left - delta)


## Whether the body is held now.
func is_held() -> bool:
	return _left > 0.0


## How long it will be held yet, in seconds.
func get_left() -> float:
	return _left


## How much of its speed the body keeps now: all of it when it is not held.
func speed_multiplier() -> float:
	return _keeps if is_held() else 1.0


## Frees the body at once.
func clear() -> void:
	_left = 0.0
	_keeps = 1.0
