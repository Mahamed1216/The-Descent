class_name StaminaPool
extends RefCounted
## Stamina with a regeneration delay and a real exhaustion penalty.
##
## Pure logic with no scene tree dependency, so the rules that combat, sprinting
## and dodging all rely on can be tested in isolation.
##
## Two rules give stamina its weight in play:
##
## 1. Spending resets a delay timer. Regeneration only resumes once the actor
##    has stopped spending for [member StaminaProfile.regen_delay] seconds, so
##    sprinting in short bursts is not free.
## 2. Reaching zero sets an exhausted state that blocks all spending until
##    stamina climbs back to [member StaminaProfile.recovery_ratio] of capacity.
##    Running a pool dry costs the actor its options for several seconds.

## Emitted when the pool reaches zero and spending locks out.
signal exhausted
## Emitted when an exhausted pool recovers enough to spend again.
signal recovered

var _profile: StaminaProfile
var _current: float
var _is_exhausted: bool = false
var _seconds_since_spend: float = 0.0


func _init(profile: StaminaProfile) -> void:
	assert(profile != null, "StaminaPool requires a StaminaProfile")
	_profile = profile
	_current = profile.capacity
	# Start outside the delay window so a fresh pool is not mid-recovery.
	_seconds_since_spend = profile.regen_delay


## Current stamina.
func get_current() -> float:
	return _current


## Maximum stamina.
func get_capacity() -> float:
	return _profile.capacity


## Current stamina as a fraction of capacity, for meters and AI checks.
func get_ratio() -> float:
	if _profile.capacity <= 0.0:
		return 0.0
	return _current / _profile.capacity


## Whether the pool is locked out after reaching zero.
func is_exhausted() -> bool:
	return _is_exhausted


## Whether [param amount] could be spent right now.
func can_spend(amount: float) -> bool:
	if _is_exhausted:
		return false
	return _current >= amount


## Spends [param amount] if possible. Returns [code]true[/code] when it was
## taken. An exhausted pool always refuses.
func try_spend(amount: float) -> bool:
	if not can_spend(amount):
		return false
	_apply_cost(amount)
	return true


## Spends as much of [param amount] as remains, used for continuous costs such
## as sprinting. Returns the amount actually taken.
##
## Unlike [method try_spend] this is allowed to empty the pool, which is how
## sprinting drives an actor into exhaustion.
func drain(amount: float) -> float:
	if _is_exhausted or amount <= 0.0:
		return 0.0
	var taken: float = minf(amount, _current)
	_apply_cost(taken)
	return taken


## Advances regeneration by [param delta] seconds.
func tick(delta: float) -> void:
	_seconds_since_spend += delta
	if _seconds_since_spend < _profile.regen_delay:
		return
	if _current >= _profile.capacity:
		return

	_current = minf(_profile.capacity, _current + _profile.regen_per_second * delta)
	_update_recovery()


## Restores stamina directly, bypassing the delay. For potions and effects.
func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	_current = minf(_profile.capacity, _current + amount)
	_update_recovery()


## Breathes by [param profile] from now on, full: a class's stamina, given as a run begins
## (decision 0069).
func use_profile(profile: StaminaProfile) -> void:
	if profile == null:
		return
	_profile = profile
	_current = _profile.capacity


## Refills the pool and clears exhaustion. For run start and respawn.
func reset() -> void:
	_current = _profile.capacity
	_seconds_since_spend = _profile.regen_delay
	if _is_exhausted:
		_is_exhausted = false
		recovered.emit()


## The pool's whole state, for an online delver's rollback to keep (decision 0053): stamina,
## whether exhausted (one or nought), and seconds since it was last spent.
func to_vector() -> Vector3:
	return Vector3(_current, 1.0 if _is_exhausted else 0.0, _seconds_since_spend)


## Puts back a state from [method to_vector]. Says nothing: a rollback replays a past that was
## already announced the first time round.
func from_vector(state: Vector3) -> void:
	_current = clampf(state.x, 0.0, _profile.capacity)
	_is_exhausted = state.y > 0.5
	_seconds_since_spend = maxf(0.0, state.z)


func _apply_cost(amount: float) -> void:
	_current = maxf(0.0, _current - amount)
	_seconds_since_spend = 0.0
	if _current <= 0.0 and not _is_exhausted:
		_is_exhausted = true
		exhausted.emit()


func _update_recovery() -> void:
	if not _is_exhausted:
		return
	if _current >= _profile.capacity * _profile.recovery_ratio:
		_is_exhausted = false
		recovered.emit()
