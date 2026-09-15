class_name VisionField
extends RefCounted
## What one viewer is currently allowed to know.
##
## This is the object the whole darkness rule funnels through. The screen mask
## and every concealment decision read the same polygon from here, so what is
## drawn and what the game will admit to cannot drift apart.
##
## A point is visible only when both halves hold:
##
## 1. **Reach.** It is inside the visibility polygon, which means unobstructed
##    line of sight within the actor's view distance. Walls, corners and closed
##    doors all remove ground from that polygon.
## 2. **Revelation.** It is lit by a light that can itself see it, or it falls
##    inside a dark vision radius.
##
## Failing either leaves the point black. A lit room behind a closed door fails
## reach. An adjacent room in line of sight but with no torch fails revelation.
## Both are required behaviours, and neither is achievable with a shader alone.

var _origin: Vector2 = Vector2.ZERO
var _profile: VisionProfile = null
var _segments: PackedVector2Array = PackedVector2Array()
var _lights: Array[LightSource] = []
var _polygon: PackedVector2Array = PackedVector2Array()


## Recomputes the field. Call when the viewer moves, a door changes, or a light
## is lit or put out.
func update(
	origin: Vector2,
	profile: VisionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource]
) -> void:
	_origin = origin
	_profile = profile
	_segments = segments
	_lights = lights
	_polygon = VisibilityPolygon.compute(origin, segments, profile.view_distance)


## The region within line of sight. Empty before the first [method update].
func get_polygon() -> PackedVector2Array:
	return _polygon


## Where the viewer was when this field was computed.
func get_origin() -> Vector2:
	return _origin


## Whether the viewer can see what is at [param point].
func is_point_visible(point: Vector2) -> bool:
	if not has_line_of_sight_to(point):
		return false
	return is_point_revealed(point)


## Whether [param point] is within unobstructed sight, ignoring light.
##
## On its own this is not enough to reveal anything. An unlit room across an
## open doorway satisfies this and must still be black.
func has_line_of_sight_to(point: Vector2) -> bool:
	return VisibilityPolygon.contains(_polygon, point)


## Whether [param point] is lit, or close enough for dark vision.
func is_point_revealed(point: Vector2) -> bool:
	if _profile == null:
		return false
	if _profile.dark_vision_radius > 0.0:
		if _origin.distance_to(point) <= _profile.dark_vision_radius:
			return true
	return LightField.is_lit(point, _lights, _segments)


## Whether any of [param points] is visible.
##
## Entities are tested at several points rather than one, so a creature is not
## revealed or hidden by a single pixel straddling a doorway.
func is_any_point_visible(points: PackedVector2Array) -> bool:
	for point in points:
		if is_point_visible(point):
			return true
	return false


## Combined brightness at [param point], for light sensitivity and for art.
func light_level_at(point: Vector2) -> float:
	return LightField.level_at(point, _lights, _segments)


## Whether the viewer is standing in light bright enough to impair it.
## Phase 7 uses this for the Eye of Cthulhu drawback.
func is_viewer_dazzled() -> bool:
	if _profile == null or _profile.light_sensitivity_threshold <= 0.0:
		return false
	return light_level_at(_origin) > _profile.light_sensitivity_threshold
