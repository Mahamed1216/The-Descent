class_name WallReveal
extends RefCounted
## Lets the player see the wall they are looking at, and nothing behind it.
##
## The visibility polygon stops where a sight line meets a wall's surface, which
## is correct for deciding what the player knows and wrong for drawing. In the
## three quarter view the art direction asks for, a wall has a top and a face, and
## both are painted inside the wall's own rectangle. Masking the screen with the
## polygon itself would paint every wall black, leaving lit floors floating in a
## void.
##
## So the screen mask uses a second polygon: the same sweep, with sight lines that
## end on a solid carried on through that one solid to where they come out. A line
## stops there even if another solid starts on the very same edge, which is what
## keeps a neighbouring room's wall, and the far half of a shut door, black.
##
## The property that makes this safe is that everything it adds lies inside a
## solid. Nothing can stand inside a wall, so revealing wall reveals no creature,
## no loot and no room. `wall_reveal_test.gd` checks that property by sampling
## rather than trusting the reasoning here.
##
## This polygon is for drawing only. Concealment and map memory keep reading the
## polygon that stops at the surface.

## How close a sight line's end must be to where it enters a solid to count as
## ending on that solid. The sweep computes the hit exactly, so this only absorbs
## floating point error.
const ENTRY_TOLERANCE: float = 1.5

## A sight line that clips a corner passes through no real depth of wall, and is
## not carried through it.
const MIN_DEPTH: float = 1.0

## Returned by [method ray_span] when a ray misses a rectangle.
const NO_SPAN: Vector2 = Vector2(-1.0, -1.0)

const NO_SOLID: int = -1

## Side of the grid the solids near the viewer are bucketed into, in pixels. A sight
## line's end asks only the solids in its own cell, since it has to lie on a solid to be
## carried through it.
const BUCKET: float = 64.0

## Returned for a cell no solid reaches, so the lookup allocates nothing.
const EMPTY_BUCKET: Array = []


## [param polygon] with the solids its sight lines end on added to it.
##
## Ground is only ever added between two neighbouring sight lines that end on the
## same solid. The four points involved, both ends and both exits, all lie in that
## one rectangle, and a rectangle is convex, so the ground between them does too.
## Pushing each vertex out on its own is not enough: where a wall crosses the edge
## of view distance, one line ends on the wall and its neighbour ends in open
## ground, and joining the pushed point to the unpushed one cuts a sliver of floor
## into the mask.
##
## Where a line is pushed on one side only, its original end and its exit are both
## emitted at the same angle. The step between them is radial, adds no area, and
## keeps the result sorted by angle around [param origin], which is what the
## shadow overlay's wedges rely on.
static func extend(
	origin: Vector2, polygon: PackedVector2Array, solids: Array[Rect2]
) -> PackedVector2Array:
	if solids.is_empty() or polygon.size() < 3:
		return polygon

	var nearby: Array[Rect2] = _cull(origin, polygon, solids)
	if nearby.is_empty():
		return polygon

	var count: int = polygon.size()
	var exits: PackedVector2Array = PackedVector2Array()
	exits.resize(count)
	var owners: PackedInt32Array = PackedInt32Array()
	owners.resize(count)
	var buckets: Dictionary = _bucket(nearby)
	for index in count:
		var candidates: Array = buckets.get(_cell_of(polygon[index]), EMPTY_BUCKET)
		owners[index] = _solid_entered(origin, polygon[index], nearby, candidates)
		exits[index] = polygon[index]
		if owners[index] != NO_SOLID:
			exits[index] = _exit_point(origin, polygon[index], nearby[owners[index]])

	var result: PackedVector2Array = PackedVector2Array()
	for index in count:
		var owner: int = owners[index]
		if owner == NO_SOLID:
			result.append(polygon[index])
			continue
		var shares_before: bool = owners[(index + count - 1) % count] == owner
		var shares_after: bool = owners[(index + 1) % count] == owner
		var first: Vector2 = exits[index] if shares_before else polygon[index]
		var last: Vector2 = exits[index] if shares_after else polygon[index]
		result.append(first)
		if last != first:
			result.append(last)
	return result


## Where a ray enters and leaves [param rect], as distances along it, or
## [constant NO_SPAN]. A ray starting inside enters at zero.
##
## [param direction] must be normalised.
static func ray_span(origin: Vector2, direction: Vector2, rect: Rect2) -> Vector2:
	var enter: float = -INF
	var leave: float = INF

	for axis in 2:
		var start: float = origin[axis]
		var step: float = direction[axis]
		var low: float = rect.position[axis]
		var high: float = rect.end[axis]
		if absf(step) < Occlusion.PARALLEL_EPSILON:
			if start < low or start > high:
				return NO_SPAN
			continue
		var near: float = (low - start) / step
		var far: float = (high - start) / step
		if near > far:
			var swap: float = near
			near = far
			far = swap
		enter = maxf(enter, near)
		leave = minf(leave, far)
		if enter > leave:
			return NO_SPAN

	if leave < 0.0:
		return NO_SPAN
	return Vector2(maxf(enter, 0.0), leave)


## Index into [param solids] of the solid the sight line to [param point] enters
## there, or [constant NO_SOLID]. Only [param candidates] are asked: the solids bucketed
## where the point is, in the order [param solids] holds them, so a tie goes the way it
## would have asking them all.
static func _solid_entered(
	origin: Vector2, point: Vector2, solids: Array[Rect2], candidates: Array
) -> int:
	var offset: Vector2 = point - origin
	var distance: float = offset.length()
	if distance <= Occlusion.ENDPOINT_EPSILON:
		return NO_SOLID

	var direction: Vector2 = offset / distance
	var best: int = NO_SOLID
	var best_exit: float = distance
	for index: int in candidates:
		var rect: Rect2 = solids[index]
		# Cheap rejection first: the point must at least be on this rectangle.
		if not rect.grow(ENTRY_TOLERANCE).has_point(point):
			continue
		var span: Vector2 = ray_span(origin, direction, rect)
		if span == NO_SPAN:
			continue
		if absf(span.x - distance) > ENTRY_TOLERANCE:
			# The line leaves this solid here, or passes it some other way. Only
			# the solid being entered at this point may be revealed.
			continue
		if span.y - span.x < MIN_DEPTH:
			continue
		if span.y > best_exit:
			best_exit = span.y
			best = index
	return best


## Which of [param solids] reach each grid cell, grown by the entry tolerance so a point
## just outside a solid still finds it, as cell to indices in ascending order.
static func _bucket(solids: Array[Rect2]) -> Dictionary:
	var buckets: Dictionary = {}
	for index in solids.size():
		var grown: Rect2 = solids[index].grow(ENTRY_TOLERANCE)
		var first: Vector2i = _cell_of(grown.position)
		var last: Vector2i = _cell_of(grown.end)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not buckets.has(cell):
					buckets[cell] = []
				# An Array rather than a packed one: a packed array is a value, so appending
				# through the dictionary would append to a copy.
				var list: Array = buckets[cell]
				list.append(index)
	return buckets


static func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i((point / BUCKET).floor())


static func _exit_point(origin: Vector2, point: Vector2, rect: Rect2) -> Vector2:
	var direction: Vector2 = (point - origin).normalized()
	return origin + direction * ray_span(origin, direction, rect).y


## Solids that any vertex of [param polygon] could touch.
static func _cull(
	origin: Vector2, polygon: PackedVector2Array, solids: Array[Rect2]
) -> Array[Rect2]:
	var reach: float = 0.0
	for point in polygon:
		reach = maxf(reach, origin.distance_squared_to(point))
	reach = sqrt(reach) + ENTRY_TOLERANCE

	var kept: Array[Rect2] = []
	for rect in solids:
		if origin.distance_to(origin.clamp(rect.position, rect.end)) <= reach:
			kept.append(rect)
	return kept
