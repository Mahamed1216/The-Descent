class_name Sight
extends RefCounted
## Whether one creature can see a particular point.
##
## The cheap counterpart to [VisionField]. That builds a whole visibility
## polygon and is the right tool for the player, whose entire screen depends on
## it. A creature only ever asks about one point, so this answers with four
## tests and no sweep, which is what makes a floor full of enemies affordable.
##
## The rules match the player's, because a creature that could see what a player
## cannot would be receiving impossible information:
##
## 1. within range,
## 2. inside the sight cone,
## 3. unobstructed line of sight,
## 4. lit, or close enough for whatever dark sight the creature has.


## Whether [param observer] can see [param target].
static func can_see(
	observer: Vector2,
	facing: Vector2,
	target: Vector2,
	profile: PerceptionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource]
) -> bool:
	var offset: Vector2 = target - observer
	var distance: float = offset.length()

	if distance > profile.sight_range:
		return false
	if not is_within_cone(facing, offset, profile.fov_degrees):
		return false
	if not Occlusion.has_line_of_sight(observer, target, segments):
		return false
	# Dark sight is a short radius, not a licence to see the whole floor.
	if distance <= profile.dark_sight_range:
		return true
	return LightField.is_lit(target, lights, segments)


## Whether [param offset] falls inside a cone of [param fov_degrees] around
## [param facing].
static func is_within_cone(facing: Vector2, offset: Vector2, fov_degrees: float) -> bool:
	if fov_degrees >= 360.0 or facing == Vector2.ZERO:
		return true
	if offset.length_squared() < 0.000001:
		return true
	return absf(facing.angle_to(offset)) <= deg_to_rad(fov_degrees) * 0.5
