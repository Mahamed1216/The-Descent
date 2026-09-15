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
## The result is star shaped around the origin, so it is always a simple polygon
## and [method Geometry2D.is_point_in_polygon] is valid on it.

## Angular nudge either side of each corner, in radians.
const CORNER_NUDGE: float = 0.00015

## Rays spread evenly around the viewer, independent of wall corners. These give
## the polygon a round edge where nothing blocks the view, so open ground fades
## out at the view distance instead of ending in a straight line.
const DEFAULT_BOUNDARY_RAYS: int = 48

## Points closer together than this are merged, to keep the polygon small.
const MERGE_DISTANCE: float = 0.05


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

	var polygon: PackedVector2Array = PackedVector2Array()
	for angle in angles:
		var direction: Vector2 = Vector2.RIGHT.rotated(angle)
		var hit: float = Occlusion.ray_hit_distance(origin, direction, nearby, max_radius)
		var distance: float = max_radius if hit < 0.0 else minf(hit, max_radius)
		var point: Vector2 = origin + direction * distance
		if polygon.is_empty() or polygon[polygon.size() - 1].distance_to(point) > MERGE_DISTANCE:
			polygon.append(point)

	# The sweep wraps around, so a first and last point that coincide is a
	# duplicate rather than a real vertex.
	if polygon.size() > 2 and polygon[0].distance_to(polygon[polygon.size() - 1]) <= MERGE_DISTANCE:
		polygon.remove_at(polygon.size() - 1)
	return polygon


## Whether [param point] lies inside [param polygon].
static func contains(polygon: PackedVector2Array, point: Vector2) -> bool:
	if polygon.size() < 3:
		return false
	return Geometry2D.is_point_in_polygon(point, polygon)


## Approximates a circle as a polygon, used to clip and to test view distance.
static func circle(centre: Vector2, radius: float, points: int = 32) -> PackedVector2Array:
	var polygon: PackedVector2Array = PackedVector2Array()
	for index in points:
		var angle: float = TAU * float(index) / float(points)
		polygon.append(centre + Vector2.RIGHT.rotated(angle) * radius)
	return polygon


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
