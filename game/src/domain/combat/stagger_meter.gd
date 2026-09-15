class_name StaggerMeter
extends RefCounted
## Accumulated impact, and the stagger it eventually causes.
##
## Separate from health because the design bible separates them: a hammer
## "punishes plate and skeletons with stagger" rather than by out-damaging a
## sword. Stagger is how a heavy weapon creates openings it does not earn
## through raw damage.
##
## Impact decays, so chip hits spread over a long fight never add up to a
## stagger. Landing several blows quickly does.
##
## While staggered, further impact is ignored. Without that an actor pinned by
## two attackers would never act again, and being stun locked to death is not a
## fight. The duration simply runs out and the actor becomes vulnerable again.

## Emitted when accumulated impact breaks the threshold.
signal staggered
## Emitted when the actor recovers and can act again.
signal recovered

var _threshold: float
var _decay_per_second: float
var _duration: float
var _current: float = 0.0
var _staggered_for: float = 0.0


func _init(threshold: float, decay_per_second: float = 18.0, duration: float = 0.55) -> void:
	_threshold = maxf(1.0, threshold)
	_decay_per_second = maxf(0.0, decay_per_second)
	_duration = maxf(0.0, duration)


## Accumulated impact so far.
func get_current() -> float:
	return _current


## Impact needed to stagger.
func get_threshold() -> float:
	return _threshold


## How close to staggering, from 0 to 1. For enemy tells and interface meters.
func get_ratio() -> float:
	return clampf(_current / _threshold, 0.0, 1.0)


## Whether the actor is currently reeling and unable to act.
func is_staggered() -> bool:
	return _staggered_for > 0.0


## Seconds of stagger left.
func get_remaining() -> float:
	return _staggered_for


## Adds [param amount] of impact. Returns [code]true[/code] if this broke the
## threshold.
##
## Ignored entirely while already staggered, which is what prevents stun locking.
func accumulate(amount: float) -> bool:
	if is_staggered() or amount <= 0.0:
		return false

	_current += amount
	if _current < _threshold:
		return false

	_current = 0.0
	_staggered_for = _duration
	staggered.emit()
	return true


## Advances decay and the stagger timer by [param delta] seconds.
func tick(delta: float) -> void:
	if is_staggered():
		_staggered_for = maxf(0.0, _staggered_for - delta)
		if not is_staggered():
			recovered.emit()
		return
	_current = maxf(0.0, _current - _decay_per_second * delta)


## Staggers immediately regardless of accumulated impact. For guard breaks and
## parries, which stagger by rule rather than by arithmetic.
func force_stagger(duration: float = -1.0) -> void:
	if is_staggered():
		return
	_current = 0.0
	_staggered_for = _duration if duration < 0.0 else duration
	staggered.emit()


## Clears impact and stagger. For run start and respawn.
func reset() -> void:
	_current = 0.0
	if is_staggered():
		_staggered_for = 0.0
		recovered.emit()
