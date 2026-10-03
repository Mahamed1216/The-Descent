class_name PoisonMeter
extends RefCounted
## Poison in a body: a dose laid by a bite or breathed from a cloud, taken a little at a
## time until it is spent or cured.
##
## A dose is the damage it will do in all. It is taken at [constant RATE] a second, so a
## heavy dose lasts longer rather than hitting harder, and a second dose adds to what is
## left of the first. Health is what it costs; nothing about it can be blocked, because by
## the time it is in the blood the guard has already failed or was never raised.

## Emitted when a body that was clean is poisoned, and when it is clean again.
signal changed(poisoned: bool)

## How much of a dose is taken each second.
const RATE: float = 3.0

## How much of a dose is taken each second by this meter: poison's [constant RATE], or
## faster for burning, which is over quicker and costs more while it lasts.
var rate: float = RATE

var _left: float = 0.0


func _init(per_second: float = RATE) -> void:
	rate = per_second


## Adds a dose of [param amount] to whatever is left of the last.
func add(amount: float) -> void:
	if amount <= 0.0:
		return
	var was: bool = is_poisoned()
	_left += amount
	if not was:
		changed.emit(true)


## How much is taken over the next [param delta] seconds: what the body loses now.
func tick(delta: float) -> float:
	if _left <= 0.0:
		return 0.0
	var taken: float = minf(_left, rate * delta)
	_left -= taken
	if _left <= 0.0:
		_left = 0.0
		changed.emit(false)
	return taken


## Clears the blood of every dose.
func cure() -> void:
	if _left <= 0.0:
		return
	_left = 0.0
	changed.emit(false)


## Whether any dose is left to take.
func is_poisoned() -> bool:
	return _left > 0.0


## How much of the doses is left to take.
func get_left() -> float:
	return _left
