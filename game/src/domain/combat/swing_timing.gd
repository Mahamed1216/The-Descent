class_name SwingTiming
extends RefCounted
## Where a swing is, packed for whoever draws it: how far through, and when it can land.
##
## The 3D view plays a character's attack to match the game's swing rather than at its own
## pace, so the blade comes down in the window the blow can land in. One value, read each
## frame: x is how far through the swing, from nought as it starts to one as it ends, or less
## than nought when there is no swing; y and z are where the active window opens and closes,
## as shares of the whole swing.


## The timing of [param attack], [param elapsed] seconds into it, or no swing for a null one.
static func of(attack: AttackDefinition, elapsed: float) -> Vector3:
	if attack == null:
		return Vector3(-1.0, 0.0, 0.0)
	var total: float = maxf(attack.total_duration(), 0.001)
	return Vector3(
		clampf(elapsed / total, 0.0, 1.0),
		attack.windup / total,
		(attack.windup + attack.active) / total
	)


## Whether [param timing] is a swing in progress.
static func is_swinging(timing: Vector3) -> bool:
	return timing.x >= 0.0


## Where in a clip of [param length] seconds, whose blow lands [param strike] seconds in, the
## swing at [param timing] has got to: played at one pace from start to finish, the pace that
## brings the clip's blow down in the middle of the swing's active window. A clip that ends
## later than the swing is left there, to blend into whatever comes next.
static func clip_time(timing: Vector3, strike: float, length: float) -> float:
	if not is_swinging(timing):
		return 0.0
	var lands: float = (timing.y + timing.z) * 0.5
	if lands <= 0.0 or strike <= 0.0:
		return timing.x * length
	return minf(length, strike * timing.x / lands)
