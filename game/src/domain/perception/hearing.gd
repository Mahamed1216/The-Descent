class_name Hearing
extends RefCounted
## Whether a noise reaches a listener.
##
## Deliberately simple and deliberately deterministic: a noise carries a radius,
## walls take a flat bite out of that radius, and anything inside what remains
## is heard. A full acoustic model would be unpredictable to play against, and
## the point of sound here is that a player can reason about it. Sprinting is
## loud, walking is quiet, and a shut door helps.


## Effective radius of [param event] for this listener, after walls.
static func effective_loudness(
	listener: Vector2, event: NoiseEvent, profile: PerceptionProfile, segments: PackedVector2Array
) -> float:
	var loudness: float = event.loudness * profile.hearing_sensitivity
	if not Occlusion.has_line_of_sight(event.position, listener, segments):
		loudness -= profile.hearing_wall_penalty
	return maxf(0.0, loudness)


## Whether [param listener] hears [param event].
static func is_audible(
	listener: Vector2, event: NoiseEvent, profile: PerceptionProfile, segments: PackedVector2Array
) -> bool:
	if event.loudness <= 0.0:
		return false
	# Out of reach even through open air: no wall can make it louder, so the walls are never
	# looked at. A floor of creatures each hearing every step made this the costly part.
	if listener.distance_to(event.position) > event.loudness * profile.hearing_sensitivity:
		return false
	var reach: float = effective_loudness(listener, event, profile, segments)
	return listener.distance_to(event.position) <= reach
