class_name HitResolver
extends RefCounted
## Whether a swing connects with a target.
##
## Pure geometry with no physics query, so reach and arc are asserted directly
## rather than inferred from whether an area happened to overlap. The scene
## layer uses a physics shape only to find nearby candidates; this decides.
##
## That split matters for the same reason the interaction selector is separate
## from its sensor: overlap answers "is something near", and the game needs
## "did that swing land", which is a different question.

## Returned when a swing connects with nothing.
const NONE: int = -1

## How far a blow may land from a target's centre and still count, for the bodies
## the player and creatures swing at. One number rather than a literal at each
## call site, because the attack sensors must reach an attack's reach plus this,
## and `world_scale_invariants_test.gd` checks that they do.
const BODY_RADIUS: float = 24.0


## Whether [param attack] thrown from [param attacker_position] facing
## [param attacker_facing] lands on a target of [param target_radius] at
## [param target_position].
static func connects(
	attacker_position: Vector2,
	attacker_facing: Vector2,
	attack: AttackDefinition,
	target_position: Vector2,
	target_radius: float = 0.0
) -> bool:
	var offset: Vector2 = target_position - attacker_position
	var distance: float = offset.length()

	if distance > attack.reach + target_radius:
		return false
	# Bodies overlapping outright have no meaningful direction between them, so
	# arc cannot be judged and the blow simply lands.
	if distance <= target_radius or distance < 0.001:
		return true
	if attacker_facing == Vector2.ZERO:
		return true

	return absf(attacker_facing.angle_to(offset)) <= deg_to_rad(attack.arc_degrees) * 0.5


## Index of the nearest connecting target in [param positions], or -1.
##
## Swings hit one target in this phase. Cleave weapons, which the design bible
## implies for axes, would return every connecting index instead.
static func nearest_connecting_index(
	attacker_position: Vector2,
	attacker_facing: Vector2,
	attack: AttackDefinition,
	positions: PackedVector2Array,
	target_radius: float = 0.0
) -> int:
	var best: int = NONE
	var best_distance: float = INF

	for index in positions.size():
		if not connects(
			attacker_position, attacker_facing, attack, positions[index], target_radius
		):
			continue
		var distance: float = attacker_position.distance_to(positions[index])
		if distance < best_distance:
			best_distance = distance
			best = index

	return best
