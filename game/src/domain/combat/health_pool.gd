class_name HealthPool
extends RefCounted
## Hit points, and the arithmetic of taking a blow.
##
## Pure logic with no scene tree dependency, so damage, resistance and death can
## be asserted without building an actor. Shaped deliberately like
## [StaminaPool], because the two are read together constantly and a matching
## shape is one less thing to remember.
##
## Applying damage is the only way the value falls. Nothing writes [member
## _current] directly, so there is one place where death can happen and one
## place that emits it.

## Emitted whenever damage lands, including non fatal blows.
signal damaged(result: DamageResult)
## Emitted once, the moment the pool reaches zero.
signal died

## Below this, a difference between raw and dealt is not worth reporting.
const SIGNIFICANT_DIFFERENCE: float = 0.05

var _capacity: float
var _current: float
var _dead: bool = false


func _init(capacity: float) -> void:
	_capacity = maxf(1.0, capacity)
	_current = _capacity


## Current hit points.
func get_current() -> float:
	return _current


## Maximum hit points.
func get_capacity() -> float:
	return _capacity


## Current hit points as a fraction of capacity, for meters and AI checks.
func get_ratio() -> float:
	return _current / _capacity


## Whether this pool has already reached zero.
func is_dead() -> bool:
	return _dead


## Applies [param packet], scaled by [param resist].
##
## Returns what happened. A pool that is already dead absorbs nothing further,
## so a corpse cannot be killed twice by two blows landing on the same frame.
func apply(packet: DamagePacket, resist: Resistances = null) -> DamageResult:
	var result: DamageResult = DamageResult.new()
	result.raw = maxf(0.0, packet.amount)
	result.kind = packet.kind

	if _dead or result.raw <= 0.0:
		return result

	var multiplier: float = 1.0 if resist == null else resist.multiplier_for(packet.kind)
	result.dealt = result.raw * maxf(0.0, multiplier)
	result.resisted = result.dealt < result.raw - SIGNIFICANT_DIFFERENCE
	result.amplified = result.dealt > result.raw + SIGNIFICANT_DIFFERENCE

	if result.dealt >= _current:
		result.overkill = result.dealt - _current
		result.killed = true
		_current = 0.0
		_dead = true
	else:
		_current -= result.dealt

	damaged.emit(result)
	if result.killed:
		died.emit()
	return result


## Restores hit points. Refused once dead: raising the dead is a gameplay event
## with its own rules, not a side effect of a heal landing late.
func heal(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var restored: float = minf(amount, _capacity - _current)
	_current += restored
	return restored


## Refills the pool and clears death. For run start and respawn.
## Shows [param current] of [param capacity] as another machine says it is: online, the instance
## server's word on a player's health, which nothing here decides (decision 0055).
func mirror(current: float, capacity: float) -> void:
	_capacity = maxf(1.0, capacity)
	_current = clampf(current, 0.0, _capacity)
	_dead = _current <= 0.0


func reset() -> void:
	_current = _capacity
	_dead = false
