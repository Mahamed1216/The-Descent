class_name EnemyPerception
extends RefCounted
## What one creature currently knows, and nothing else.
##
## This class is the whole reason the Phase 4 acceptance criterion can be met.
## The requirement is that enemies must not receive impossible information, and
## the only way to guarantee that is structurally: an [Enemy] holds no reference
## to the player for the purpose of deciding anything. It holds one of these.
##
## A candidate position is passed *into* [method sense], which decides from
## light, line of sight, range and facing whether the creature is allowed to
## know it. Every decision the AI then makes reads only:
##
## - [method get_last_known_position]
## - [method is_target_visible]
## - [method get_awareness]
##
## So a creature walks towards where it last *knew* you were, not where you are.
## Step out of the light and stand still, and the last known position sits
## exactly where you left it while you walk away. That is asserted directly in
## `enemy_perception_test.gd`.
##
## Hearing records the position of the *noise*, not of whatever made it. A
## noise is a snapshot of a place and a moment, so a creature that hears you
## investigates where you were when you made the sound.

## Emitted the first time a target is seen after being lost.
signal target_spotted(position: Vector2)
## Emitted when a target that was visible is no longer.
signal target_lost(last_known: Vector2)
## Emitted when a noise is heard.
signal noise_heard(position: Vector2, kind: StringName)

## Awareness at or above which a creature is considered to have committed.
const ALERT_THRESHOLD: float = 0.6

var _awareness: float = 0.0
var _visible: bool = false
var _last_known: Vector2 = Vector2.ZERO
var _has_last_known: bool = false
var _seconds_since_contact: float = INF


## Updates sight for this tick.
##
## [param candidate] is where the target actually is. Whether any of it is
## recorded depends entirely on what [Sight] allows.
func sense(
	observer: Vector2,
	facing: Vector2,
	candidate: Vector2,
	profile: PerceptionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource],
	delta: float
) -> void:
	_seconds_since_contact += delta
	var was_visible: bool = _visible
	_visible = Sight.can_see(observer, facing, candidate, profile, segments, lights)

	if _visible:
		_awareness = minf(1.0, _awareness + profile.awareness_gain * delta)
		_last_known = candidate
		_has_last_known = true
		_seconds_since_contact = 0.0
		if not was_visible:
			target_spotted.emit(candidate)
		return

	_awareness = maxf(0.0, _awareness - profile.awareness_decay * delta)
	if was_visible:
		target_lost.emit(_last_known)
	if _seconds_since_contact > profile.memory_seconds:
		_has_last_known = false


## Records a noise, if it can be heard.
##
## Hearing raises suspicion rather than confirming a target: awareness is nudged
## up to a threshold rather than filled, so a creature investigates a sound
## instead of charging straight at whoever made it.
func hear(
	listener: Vector2, event: NoiseEvent, profile: PerceptionProfile, segments: PackedVector2Array
) -> void:
	if not Hearing.is_audible(listener, event, profile, segments):
		return

	_last_known = event.position
	_has_last_known = true
	_seconds_since_contact = 0.0
	_awareness = maxf(_awareness, profile.hearing_awareness)
	noise_heard.emit(event.position, event.kind)


## Whether the target is in sight this instant.
func is_target_visible() -> bool:
	return _visible


## Where the creature last knew the target to be.
##
## Stale by design. Nothing updates this except a successful sighting or an
## audible noise.
func get_last_known_position() -> Vector2:
	return _last_known


## Whether there is any last known position worth walking to.
func has_last_known() -> bool:
	return _has_last_known


## How committed the creature is, from 0 to 1.
func get_awareness() -> float:
	return _awareness


## Whether the creature has committed to a target.
func is_alert() -> bool:
	return _awareness >= ALERT_THRESHOLD


## Seconds since the target was last seen or heard.
func get_seconds_since_contact() -> float:
	return _seconds_since_contact


## Forgets everything. For respawn and for leaving a floor.
func reset() -> void:
	_awareness = 0.0
	_visible = false
	_has_last_known = false
	_seconds_since_contact = INF
