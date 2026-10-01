class_name SightLines
extends RefCounted
## The walls within reach of one point, sorted so a line from that point is tested only
## against the walls it could cross.
##
## A line from the point can only cross a wall whose ends lie either side of it as the
## point sees them, so the walls are sorted into slices of the turn around the point by
## the arc each spans ([method VisibilityPolygon.sort_into_slices]), and a line is tested
## against its own slice alone. The answers are the ones [Occlusion] gives testing every
## wall; only the walls a line could never reach go untested.
##
## Made once for a point and asked many times: for the viewer, once per sight polygon;
## for a light, once for as long as it stands where it is and the walls stay as they are,
## which for a brazier is the whole floor.

## Where the lines start, and how far from there they may be asked about.
var origin: Vector2 = Vector2.ZERO
var reach: float = 0.0

var _walls: PackedVector2Array = PackedVector2Array()
var _slices: VisibilityPolygon.Slices = null


## The walls of [param segments] within [param within] of [param point], sorted.
static func around(point: Vector2, segments: PackedVector2Array, within: float) -> SightLines:
	var lines: SightLines = SightLines.new()
	lines.origin = point
	lines.reach = within
	lines._walls = Occlusion.cull_to_radius(point, segments, within)
	lines._slices = VisibilityPolygon.sort_into_slices(point, lines._walls)
	return lines


## The walls within reach, as consecutive pairs.
func walls() -> PackedVector2Array:
	return _walls


## The walls sorted into slices of the turn, nearest first in each.
func slices() -> VisibilityPolygon.Slices:
	return _slices


## How far along [param direction], cast at [param angle], the nearest wall is, up to
## [param max_distance]; or [constant Occlusion.NO_HIT].
func hit_distance(direction: Vector2, angle: float, max_distance: float) -> float:
	return VisibilityPolygon.nearest_hit(
		origin, direction, _walls, _slices, VisibilityPolygon.slice_of(angle), max_distance
	)


## Whether nothing stands between the origin and [param point], as
## [method Occlusion.has_line_of_sight] would say. Only ever asked within reach: a point
## further off is past every wall that was kept, and is answered no.
func sees(point: Vector2) -> bool:
	var offset: Vector2 = point - origin
	var distance: float = offset.length()
	if distance <= Occlusion.ENDPOINT_EPSILON:
		return true
	if distance > reach:
		return false
	var hit: float = hit_distance(
		offset / distance, offset.angle(), distance - Occlusion.ENDPOINT_EPSILON
	)
	return hit < 0.0
