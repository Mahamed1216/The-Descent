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

## How far outside an edge to look for the stone that buries it, and how far in
## from its corners, in pixels. Smaller than any tile, larger than any rounding.
const PROBE: float = 1.0

## Side of the grid the buried edge test buckets walls into, in pixels.
##
## Wider than a wall is thick and narrower than a room, so a wall lands in a
## handful of buckets and a bucket holds a handful of walls.
const BUCKET: float = 256.0

## Returned for a grid cell no wall reaches, so the lookup allocates nothing.
const EMPTY_BUCKET: Array = []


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


## Segments for a whole set of walls, leaving out every edge with stone on both
## sides.
##
## A sweep costs roughly the square of the segments near the viewer: every corner
## fires three rays and every ray is tested against every segment. Rooms in the
## reference shape language are built out of many small rectangles, stepped
## corners, wall niches, stubs by the doorway, and a third of the edges that gives
## are buried inside the stone where no sight line can ever reach them. Dropping
## them is free accuracy: a ray that would have hit a buried edge has to cross the
## face of whatever buries it first, and that face is still here.
##
## Measured on the catacombs: 613 segments a floor before, 405 after, and the
## median sweep from 344ms back to the low hundreds.
##
## The test for a buried edge used to ask every other rectangle on the floor,
## which is quadratic and showed up the moment floors were made bigger: 6ms at
## twelve rooms, 111ms at forty eight, 183ms at sixty. A wall can only be buried
## by one it touches, so the rectangles are bucketed by position first and each
## edge asks its own neighbourhood.
static func rects_to_segments(rects: Array[Rect2]) -> PackedVector2Array:
	var buckets: Dictionary = _bucket(rects)
	var segments: PackedVector2Array = PackedVector2Array()
	for index in rects.size():
		var rect: Rect2 = rects[index]
		var corners: Array[Vector2] = [
			rect.position,
			rect.position + Vector2(rect.size.x, 0.0),
			rect.end,
			rect.position + Vector2(0.0, rect.size.y),
		]
		var outwards: Array[Vector2] = [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
		for edge in 4:
			var from: Vector2 = corners[edge]
			var to: Vector2 = corners[(edge + 1) % 4]
			if _is_buried(rects, buckets, index, from, to, outwards[edge]):
				continue
			segments.append(from)
			segments.append(to)
	return segments


## Whether one rectangle covers the whole of this edge from the outside, which is
## what makes the edge unreachable by any sight line.
##
## Two rectangles that each cover half of it do not count. The test is deliberately
## the simple one: missing a buried edge costs a little speed, wrongly dropping a
## visible one would open a hole in a wall.
##
## Only the rectangles registered in the near probe's own bucket are asked, which
## is exact rather than an approximation: burying requires covering that probe,
## and anything covering it was registered there.
static func _is_buried(
	rects: Array[Rect2],
	buckets: Dictionary,
	index: int,
	from: Vector2,
	to: Vector2,
	outward: Vector2
) -> bool:
	var along: Vector2 = (to - from).normalized() * PROBE
	var near: Vector2 = from + outward * PROBE + along
	var far: Vector2 = to + outward * PROBE - along
	for other: int in buckets.get(_cell_of(near), EMPTY_BUCKET):
		if other == index:
			continue
		if rects[other].has_point(near) and rects[other].has_point(far):
			return true
	return false


## Which rectangles touch each grid cell, as cell to indices into [param rects].
static func _bucket(rects: Array[Rect2]) -> Dictionary:
	var buckets: Dictionary = {}
	for index in rects.size():
		var rect: Rect2 = rects[index]
		# Grown by the probe distance, so a rectangle that buries an edge lying
		# just outside it is registered in the cell that edge probes into.
		var grown: Rect2 = rect.grow(PROBE)
		var first: Vector2i = _cell_of(grown.position)
		var last: Vector2i = _cell_of(grown.end)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not buckets.has(cell):
					buckets[cell] = []
				# Held as an Array rather than a packed one: a packed array is a
				# value, so appending through the dictionary would append to a copy.
				var list: Array = buckets[cell]
				list.append(index)
	return buckets


static func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i((point / BUCKET).floor())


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
