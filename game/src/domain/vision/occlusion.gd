class_name Occlusion
extends RefCounted
## Ray and line of sight tests against wall segments.
##
## Pure geometry with no scene tree or physics server dependency, so the rules
## that decide what a player is allowed to know are deterministic and can be
## asserted directly. Physics raycasts were rejected for this: they depend on
## world state and frame timing, and the engineering rules require determinism.
##
## Segments are passed as a flat [PackedVector2Array] of consecutive pairs, so
## [code][a0, b0, a1, b1, ...][/code] is two segments. Flat packed arrays keep
## the per frame cost down; the array must have an even length.

## Returned when a ray hits nothing.
const NO_HIT: float = -1.0

## Guards against division by zero on rays parallel to a segment.
const PARALLEL_EPSILON: float = 0.000001

## Pulls line of sight checks just short of their endpoint, so an object sitting
## exactly on a wall corner is not judged to be blocked by that same corner.
const ENDPOINT_EPSILON: float = 0.01


## Distance along [param direction] to the nearest segment, or [constant NO_HIT].
##
## [param direction] must be normalised for the result to be a distance.
static func ray_hit_distance(
	origin: Vector2, direction: Vector2, segments: PackedVector2Array, max_distance: float
) -> float:
	var nearest: float = NO_HIT
	var index: int = 0
	while index + 1 < segments.size():
		var hit: float = ray_segment_distance(
			origin, direction, segments[index], segments[index + 1]
		)
		if hit >= 0.0 and hit <= max_distance and (nearest < 0.0 or hit < nearest):
			nearest = hit
		index += 2
	return nearest


## Distance along [param direction] to segment [param a]-[param b], or
## [constant NO_HIT].
static func ray_segment_distance(
	origin: Vector2, direction: Vector2, a: Vector2, b: Vector2
) -> float:
	var edge: Vector2 = b - a
	var denominator: float = direction.cross(edge)
	if absf(denominator) < PARALLEL_EPSILON:
		return NO_HIT

	var offset: Vector2 = a - origin
	var along_ray: float = offset.cross(edge) / denominator
	var along_edge: float = offset.cross(direction) / denominator
	if along_ray < 0.0 or along_edge < 0.0 or along_edge > 1.0:
		return NO_HIT
	return along_ray


## Whether nothing stands between [param from] and [param to].
static func has_line_of_sight(from: Vector2, to: Vector2, segments: PackedVector2Array) -> bool:
	var offset: Vector2 = to - from
	var distance: float = offset.length()
	if distance <= ENDPOINT_EPSILON:
		return true

	var hit: float = ray_hit_distance(
		from, offset / distance, segments, distance - ENDPOINT_EPSILON
	)
	return hit < 0.0


## Drops segments that cannot influence anything within [param radius] of
## [param origin].
##
## Visibility is recomputed every time the viewer moves, so discarding distant
## walls first is what keeps a large floor affordable.
static func cull_to_radius(
	origin: Vector2, segments: PackedVector2Array, radius: float
) -> PackedVector2Array:
	var kept: PackedVector2Array = PackedVector2Array()
	var index: int = 0
	while index + 1 < segments.size():
		var a: Vector2 = segments[index]
		var b: Vector2 = segments[index + 1]
		if origin.distance_to(Geometry2D.get_closest_point_to_segment(origin, a, b)) <= radius:
			kept.append(a)
			kept.append(b)
		index += 2
	return kept


## Builds the four segments of a rectangle, for walls and closed doors.
static func rect_to_segments(rect: Rect2) -> PackedVector2Array:
	var top_left: Vector2 = rect.position
	var top_right: Vector2 = rect.position + Vector2(rect.size.x, 0.0)
	var bottom_right: Vector2 = rect.position + rect.size
	var bottom_left: Vector2 = rect.position + Vector2(0.0, rect.size.y)
	return PackedVector2Array(
		[
			top_left,
			top_right,
			top_right,
			bottom_right,
			bottom_right,
			bottom_left,
			bottom_left,
			top_left,
		]
	)
