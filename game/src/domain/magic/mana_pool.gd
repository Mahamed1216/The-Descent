class_name ManaPool
extends RefCounted
## Mana: what a focus's spells are paid for in. Decision 0071.
##
## Pure logic, like [StaminaPool], so the rules can be tested without a scene. The Phase 13 plan
## took them from the games of this kind: magic in a game of attrition must be something a run
## spends, not a tap that refills.
##
## - **Spent** a spell at a time, up front, as a swing's stamina is: a cast broken by a stagger
##   loses half of what it cost.
## - **Returns slowly**, at [constant REGEN_PER_SECOND], and only once [constant REGEN_DELAY]
##   seconds have passed without casting or being hit.
## - **Returns fast while meditating** ([constant MEDITATION_PER_SECOND]): kneeling still with the
##   key held and no light burning in hand. A hit breaks it.
## - **A mana draught** puts back half the pool at once ([ManaDraughtItem]).
##
## How much a body holds is its class's ([member ClassDefinition.mana]); every class has some.

## How fast mana returns on its own, and after how long without casting or being struck.
const REGEN_PER_SECOND: float = 2.0
const REGEN_DELAY: float = 4.0

## How fast it returns while meditating.
const MEDITATION_PER_SECOND: float = 10.0

## What a body holds when nothing has said: the most a class without a say would.
const DEFAULT_CAPACITY: float = 30.0

var _capacity: float = DEFAULT_CAPACITY
var _current: float = DEFAULT_CAPACITY
var _seconds_since: float = REGEN_DELAY


func _init(capacity: float = DEFAULT_CAPACITY) -> void:
	set_capacity(capacity)


## How much mana there is now.
func get_current() -> float:
	return _current


## The most there can be.
func get_capacity() -> float:
	return _capacity


## How full, from nought to one, for the meter.
func get_ratio() -> float:
	return 0.0 if _capacity <= 0.0 else _current / _capacity


## Holds [param capacity] from now on, full: a class's mana, given as a run begins.
func set_capacity(capacity: float) -> void:
	_capacity = maxf(0.0, capacity)
	_current = _capacity
	_seconds_since = REGEN_DELAY


## Whether [param cost] could be paid now.
func can_spend(cost: float) -> bool:
	return cost >= 0.0 and _current >= cost


## Pays [param cost] if there is enough, and holds back returning mana for a while. Whether it
## was paid.
func try_spend(cost: float) -> bool:
	if not can_spend(cost):
		return false
	_current -= cost
	_seconds_since = 0.0
	return true


## Puts back [param amount], up to the most there can be: a draught, or half a broken cast.
func restore(amount: float) -> void:
	if amount > 0.0:
		_current = minf(_capacity, _current + amount)


## Being struck holds back returning mana, as casting does.
func interrupt() -> void:
	_seconds_since = 0.0


## Runs [param delta] seconds: fast while [param meditating], slowly once the delay has passed,
## and not at all before.
func tick(delta: float, meditating: bool = false) -> void:
	_seconds_since += delta
	if meditating:
		_current = minf(_capacity, _current + MEDITATION_PER_SECOND * delta)
	elif _seconds_since >= REGEN_DELAY:
		_current = minf(_capacity, _current + REGEN_PER_SECOND * delta)


## The pool's whole state, for an online delver's rollback to keep: mana, and seconds since it
## was last spent or struck. Its capacity is its class's, set as the delver is stood up.
func to_vector() -> Vector2:
	return Vector2(_current, _seconds_since)


## Puts back a state from [method to_vector].
func from_vector(state: Vector2) -> void:
	_current = clampf(state.x, 0.0, _capacity)
	_seconds_since = maxf(0.0, state.y)
