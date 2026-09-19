class_name VisibilityPolygon
extends RefCounted
## The region a viewer can physically see, as a polygon.
##
## This is the single source of truth for darkness. The same polygon both masks
## the screen and answers [method contains] for every entity that could leak
## information. Computing those separately would let them drift, and a client
## that draws black while still holding live enemy positions is a wallhack
## waiting for Phase 11 multiplayer.
##
## Construction is the standard angular sweep: fire a ray at every wall corner
## plus a nudge either side of it, take the nearest hit, then sort the hits by
## angle. The nudged rays are what let the polygon slip past a corner and run on
## to the wall behind it, which is what makes a corridor open up as the viewer
## steps into it.
##
## The result is star shaped around the origin and sorted by angle, which is what
## lets [method contains_in_sweep] find the wedge a point is in by binary search.

## Angular nudge either side of each corner, in radians.
const CORNER_NUDGE: float = 0.00015

## Rays spread evenly around the viewer, independent of wall corners. These give
## the polygon a round edge where nothing blocks the view, so open ground fades
## out at the view distance instead of ending in a straight line.
const DEFAULT_BOUNDARY_RAYS: int = 48

## Points closer together than this are merged, to keep the polygon small.
const MERGE_DISTANCE: float = 0.1


## Returns the visible region around [param origin], clipped to
## [param max_radius].
static func compute(
	origin: Vector2,
	segments: PackedVector2Array,
	max_radius: float,
	boundary_rays: int = DEFAULT_BOUNDARY_RAYS
) -> PackedVector2Array:
	if max_radius <= 0.0:
		return PackedVector2Array()

	var nearby: PackedVector2Array = Occlusion.cull_to_radius(origin, segments, max_radius)
	var angles: PackedFloat32Array = _gather_angles(origin, nearby, boundary_rays)
	angles.sort()
	angles = _without_duplicates(angles)

	var hits: PackedVector2Array = PackedVector2Array()
	for angle in angles:
		var direction: Vector2 = Vector2.RIGHT.rotated(angle)
		var hit: float = Occlusion.ray_hit_distance(origin, direction, nearby, max_radius)
		var distance: float = max_radius if hit < 0.0 else minf(hit, max_radius)
		hits.append(origin + direction * distance)
	hits = _sorted_by_bearing(origin, hits, angles)

	var polygon: PackedVector2Array = PackedVector2Array()
	for point in hits:
		if polygon.is_empty() or polygon[polygon.size() - 1].distance_to(point) > MERGE_DISTANCE:
			polygon.append(point)

	# The sweep wraps around, so a first and last point that coincide is a
	# duplicate rather than a real vertex.
	if polygon.size() > 2 and polygon[0].distance_to(polygon[polygon.size() - 1]) <= MERGE_DISTANCE:
		polygon.remove_at(polygon.size() - 1)
	return polygon


## Whether [param point] lies inside [param polygon].
##
## Counts edge crossings along a horizontal line, taking each edge as closed at
## one end and open at the other, so a line through a vertex crosses once.
##
## [method Geometry2D.is_point_in_polygon] was used here and leaked. It draws its
## test line diagonally towards a far corner and counts both edges when that line
## passes through a vertex. A sweep lays long runs of vertices along every wall,
## so this is not rare in practice: sampled over two rooms it reported 26 points
## as in sight that were behind walls, some in whole diagonal rows inside the
## neighbouring room. A creature on one of those rows in a lit room would have
## been drawn.
##
## Linear in the vertex count, so per frame queries go through
## [method contains_in_sweep] instead.
static func contains(polygon: PackedVector2Array, point: Vector2) -> bool:
	var count: int = polygon.size()
	if count < 3:
		return false

	var inside: bool = false
	var previous: Vector2 = polygon[count - 1]
	for current in polygon:
		if (current.y > point.y) != (previous.y > point.y):
			var crossing: float = (
				current.x
				+ (point.y - current.y) / (previous.y - current.y) * (previous.x - current.x)
			)
			if point.x < crossing:
				inside = not inside
		previous = current
	return inside


## The angle of each vertex of a sweep polygon around [param origin], unwrapped so
## the list only ever rises. Computed once per sweep for
## [method contains_in_sweep].
##
## A sweep is already in bearing order from minus pi to pi, so this normally only
## copies. The unwrap is for polygons derived from a sweep, whose extra vertices can
## read a rounding error either side of the seam: any angle more than half a turn
## below its predecessor has a full turn added. No two neighbouring vertices are
## half a turn apart, because the boundary rays alone are far closer than that.
static func sweep_angles(origin: Vector2, polygon: PackedVector2Array) -> PackedFloat64Array:
	var angles: PackedFloat64Array = PackedFloat64Array()
	angles.resize(polygon.size())
	var previous: float = -INF
	for index in polygon.size():
		var angle: float = (polygon[index] - origin).angle()
		while angle < previous - PI:
			angle += TAU
		angles[index] = angle
		previous = angle
	return angles


## Whether [param point] lies inside [param polygon], a polygon swept around
## [param origin] with [param angles] from [method sweep_angles].
##
## A sweep polygon is a fan of wedges around its origin sorted by angle, so the
## wedge a point falls in can be found by binary search, and the point is inside
## exactly when it is on the origin's side of that wedge's outer edge. That is
## exact at vertices, where [method Geometry2D.is_point_in_polygon] is not, and
## logarithmic, which matters because concealment asks it for every sample point
## of every hidden entity every frame.
static func contains_in_sweep(
	origin: Vector2, polygon: PackedVector2Array, angles: PackedFloat64Array, point: Vector2
) -> bool:
	var count: int = polygon.size()
	if count < 3 or angles.size() != count:
		return false

	var offset: Vector2 = point - origin
	if offset.is_zero_approx():
		return true

	# Into the half open turn the unwrapped angles start at.
	var angle: float = angles[0] + fposmod(offset.angle() - angles[0], TAU)
	var after: int = angles.bsearch(angle, false)
	var inner: Vector2 = polygon[after - 1]
	var outer: Vector2 = polygon[after % count]

	var edge: Vector2 = outer - inner
	var origin_side: float = edge.cross(origin - inner)
	var point_side: float = edge.cross(point - inner)
	if is_zero_approx(origin_side):
		# The edge runs straight through the origin: a zero width wedge, which
		# holds only the ray itself out to its further end.
		return offset.length() <= maxf(inner.distance_to(origin), outer.distance_to(origin))
	return point_side * origin_side >= 0.0


## Approximates a circle as a polygon, used to clip and to test view distance.
static func circle(centre: Vector2, radius: float, points: int = 32) -> PackedVector2Array:
	var polygon: PackedVector2Array = PackedVector2Array()
	for index in points:
		var angle: float = TAU * float(index) / float(points)
		polygon.append(centre + Vector2.RIGHT.rotated(angle) * radius)
	return polygon


## [param hits] in order of the direction each one actually lies in from
## [param origin], rather than the angle of the ray that found it.
##
## Those two orders differ at the seam where angles wrap from plus pi to minus pi,
## and that difference leaked. A ray cast at minus pi is rotated with single
## precision and comes out pointing a hair below due west, so it slips under a
## corner level with the viewer and lands on the far wall; the ray at plus pi comes
## out a hair above and stops on the corner. Sorted by ray angle, the first sits at
## the start of the polygon and the second at the end, and the edge joining them
## back across the seam cut a triangle behind the corner into the polygon. From a
## doorway level with a pillar's edge, the ground behind the pillar counted as in
## sight, for concealment and for the screen alike.
##
## Insertion sort, because the sweep is already in order everywhere but the seam,
## so only the few hits on the wrong side of it move.
static func _sorted_by_bearing(
	origin: Vector2, hits: PackedVector2Array, rays: PackedFloat32Array
) -> PackedVector2Array:
	var bearings: PackedFloat64Array = PackedFloat64Array()
	bearings.resize(hits.size())
	for index in hits.size():
		var offset: Vector2 = hits[index] - origin
		# A hit on the viewer itself has no direction of its own; the ray's will do.
		bearings[index] = (
			wrapf(rays[index], -PI, PI) if offset.is_zero_approx() else offset.angle()
		)

	for index in range(1, hits.size()):
		var bearing: float = bearings[index]
		var hit: Vector2 = hits[index]
		var slot: int = index - 1
		while slot >= 0 and bearings[slot] > bearing:
			bearings[slot + 1] = bearings[slot]
			hits[slot + 1] = hits[slot]
			slot -= 1
		bearings[slot + 1] = bearing
		hits[slot + 1] = hit
	return hits


## [param sorted] with rays that land on top of each other left out.
##
## Walls are rectangles, and rectangles share corners: a stepped corner in a wall
## band has four rectangles meeting at one point, and each of them asks for the
## same three rays. Every ray costs a test against every nearby segment, so the
## duplicates are the most expensive thing in the sweep that changes nothing.
##
## Half a corner nudge apart, which at the far edge of view distance is a twentieth
## of a pixel: two rays that close cannot land on different sides of anything the
## screen can draw.
static func _without_duplicates(sorted: PackedFloat32Array) -> PackedFloat32Array:
	var kept: PackedFloat32Array = PackedFloat32Array()
	var last: float = -INF
	var closest: float = CORNER_NUDGE * 0.5
	for angle in sorted:
		if angle - last < closest:
			continue
		kept.append(angle)
		last = angle
	return kept


static func _gather_angles(
	origin: Vector2, segments: PackedVector2Array, boundary_rays: int
) -> PackedFloat32Array:
	var angles: PackedFloat32Array = PackedFloat32Array()

	for point in segments:
		var angle: float = (point - origin).angle()
		angles.append(angle - CORNER_NUDGE)
		angles.append(angle)
		angles.append(angle + CORNER_NUDGE)

	for index in maxi(boundary_rays, 3):
		angles.append(-PI + TAU * float(index) / float(maxi(boundary_rays, 3)))

	return angles
