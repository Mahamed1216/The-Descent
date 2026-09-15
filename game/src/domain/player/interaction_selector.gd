class_name InteractionSelector
extends RefCounted
## Chooses which nearby thing an actor would interact with.
##
## Takes plain positions rather than nodes so the rule is unit testable without
## building a scene. The controller passes in whatever its sensor found.
##
## Selection blends distance with how squarely the candidate sits in front of
## the actor. Distance alone is wrong in this game: standing between a door and
## a chest and pressing interact should open the one being faced, not whichever
## happens to be a pixel closer. Candidates behind the actor are rejected
## outright.

## Returned when nothing is eligible.
const NONE: int = -1

## Minimum alignment with the facing direction, as a dot product. Slightly
## negative so something just past the shoulder still counts.
const MIN_ALIGNMENT: float = -0.2


## Returns the index of the best candidate in [param positions], or
## [constant NONE].
##
## [param facing] should be a unit vector. [param facing_weight] trades distance
## against alignment: 0 selects purely by distance, higher values increasingly
## favour whatever is directly ahead.
static func pick_best_index(
	origin: Vector2,
	facing: Vector2,
	positions: PackedVector2Array,
	max_range: float,
	facing_weight: float = 1.0
) -> int:
	if positions.is_empty() or max_range <= 0.0:
		return NONE

	var facing_unit: Vector2 = facing.normalized() if facing != Vector2.ZERO else Vector2.ZERO
	var best_index: int = NONE
	var best_score: float = INF

	for index in positions.size():
		var offset: Vector2 = positions[index] - origin
		var distance: float = offset.length()
		if distance > max_range:
			continue

		var alignment: float = 1.0
		if facing_unit != Vector2.ZERO and distance > 0.0:
			alignment = facing_unit.dot(offset / distance)
			if alignment < MIN_ALIGNMENT:
				continue

		# Lower is better: near and straight ahead beats far and off to the side.
		var score: float = (distance / max_range) + facing_weight * (1.0 - alignment) * 0.5
		if score < best_score:
			best_score = score
			best_index = index

	return best_index
