class_name LightField
extends RefCounted
## Whether a point is lit, accounting for walls and closed doors.
##
## A light only illuminates what it can actually reach. Light stopping at solid
## walls and closed doors is a stated art direction rule and a gameplay one: an
## adjacent room with a torch in it must stay black until the door opens.

## Brightness below which a point counts as unlit. Not zero, because a point at
## the very edge of a light's reach should not be treated as revealed.
const LIT_THRESHOLD: float = 0.04


## Total brightness at [param point] from every light that can see it.
static func level_at(
	point: Vector2, lights: Array[LightSource], segments: PackedVector2Array
) -> float:
	var total: float = 0.0
	for light in lights:
		var contribution: float = light.level_at(point)
		if contribution <= 0.0:
			continue
		# Charged only for lights already in range, since the ray cast is the
		# expensive half of this test.
		if not Occlusion.has_line_of_sight(light.position, point, segments):
			continue
		total += contribution
	return total


## Whether [param point] is lit well enough to reveal what is there.
static func is_lit(
	point: Vector2, lights: Array[LightSource], segments: PackedVector2Array
) -> bool:
	return level_at(point, lights, segments) > LIT_THRESHOLD


## Lights that are burning and could reach [param point], ignoring walls.
## Used to skip work, never to decide visibility on its own.
static func lights_in_range(point: Vector2, lights: Array[LightSource]) -> Array[LightSource]:
	var reachable: Array[LightSource] = []
	for light in lights:
		if light.enabled and light.position.distance_to(point) < light.radius:
			reachable.append(light)
	return reachable
