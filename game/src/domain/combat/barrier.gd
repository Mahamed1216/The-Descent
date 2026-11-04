class_name Barrier
extends RefCounted
## A ward raised about a body: the next blow within a while is turned, up to an amount, and the
## ward is spent on it, whatever of it was used. Decision 0071.

var _amount: float = 0.0
var _left: float = 0.0


## Raises a ward that turns up to [param amount] of the next blow within [param seconds].
func raise(amount: float, seconds: float) -> void:
	_amount = maxf(0.0, amount)
	_left = maxf(0.0, seconds)


## Whether a ward is up now.
func is_up() -> bool:
	return _left > 0.0 and _amount > 0.0


## How much it would turn.
func get_amount() -> float:
	return _amount if is_up() else 0.0


## Lets [param delta] seconds pass: a ward no blow came for falls.
func tick(delta: float) -> void:
	_left = maxf(0.0, _left - delta)


## Turns what it can of a blow of [param damage], and is spent. What still lands.
func absorb(damage: float) -> float:
	if not is_up() or damage <= 0.0:
		return damage
	var through: float = maxf(0.0, damage - _amount)
	_amount = 0.0
	_left = 0.0
	return through


## Takes it down unused.
func drop() -> void:
	_amount = 0.0
	_left = 0.0
