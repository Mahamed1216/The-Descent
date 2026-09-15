class_name GuardState
extends RefCounted
## The timeline of a raised guard, including the parry window.
##
## Pure logic driven by an explicit clock rather than by frames, so the 0.30
## second parry window can be asserted exactly instead of approximated by
## counting frames at whatever rate the test happened to run.
##
## Phases are returned as plain integers holding an [enum Phase] value. GDScript
## cannot use a class's own enum as a type annotation inside that same class.

## Which part of the guard timeline is running.
enum Phase { DOWN, PARRY, RECOVERY, BLOCKING }

var _profile: BlockProfile
var _raised: bool = false
var _raised_at: float = 0.0
var _parry_granted: bool = false
var _last_parry_at: float = -INF


func _init(profile: BlockProfile) -> void:
	assert(profile != null, "GuardState requires a BlockProfile")
	_profile = profile


## Raises the guard at [param now].
##
## A parry window is granted only when the cooldown has elapsed. Raising again
## inside the cooldown puts the guard straight up with no parry and no recovery
## gap, which is what stops the window being refreshed by mashing.
func raise_guard(now: float) -> void:
	if _raised:
		return
	_raised = true
	_raised_at = now
	_parry_granted = now - _last_parry_at >= _profile.parry_cooldown
	if _parry_granted:
		_last_parry_at = now


## Lowers the guard. The cooldown keeps running.
func lower_guard() -> void:
	_raised = false
	_parry_granted = false


## Which [enum Phase] the guard is in at [param now].
func phase_at(now: float) -> int:
	if not _raised:
		return Phase.DOWN
	if not _parry_granted:
		return Phase.BLOCKING

	var elapsed: float = now - _raised_at
	if elapsed < _profile.parry_window:
		return Phase.PARRY
	if elapsed < _profile.parry_window + _profile.parry_recovery:
		return Phase.RECOVERY
	return Phase.BLOCKING


## Whether a parry would deflect right now.
func can_parry_at(now: float) -> bool:
	return phase_at(now) == Phase.PARRY


## Whether the guard actually protects at [param now].
##
## False during recovery: that gap is the cost of reaching for a parry.
func is_protecting_at(now: float) -> bool:
	var phase: int = phase_at(now)
	return phase == Phase.PARRY or phase == Phase.BLOCKING


## Whether the guard is raised at all, protecting or not.
func is_raised() -> bool:
	return _raised


## Seconds until a fresh parry window could be earned. Zero when ready.
func parry_ready_in(now: float) -> float:
	return maxf(0.0, _profile.parry_cooldown - (now - _last_parry_at))


## Clears the guard and the cooldown. For run start and respawn.
func reset() -> void:
	_raised = false
	_parry_granted = false
	_last_parry_at = -INF
