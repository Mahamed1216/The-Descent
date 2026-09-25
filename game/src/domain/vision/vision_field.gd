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

## Extra sight in complete darkness from eyes adjusting, in pixels, as [DarkSight]
## works it out. Zero when the viewer has none.
var adapted_dark_sight: float = 0.0

var _origin: Vector2 = Vector2.ZERO
var _profile: VisionProfile = null
var _segments: PackedVector2Array = PackedVector2Array()
## The walls close enough to matter to this viewer, worked out once per update.
##
## Every lighting question this field answers is a ray between a light in range
## of a point and a point inside the sweep, so no such ray leaves a disc around
## the origin of the view distance plus the widest light. A wall outside that
## disc cannot cross any of them, which makes dropping it exact rather than an
## approximation.
##
## Without this, deciding whether one urn is lit costs a ray against every wall
## on the floor, and that is paid per sample point, per concealable, per frame.
## Measured on the catacombs at 48 rooms: 1.19ms for one such query against the
## whole floor, against 0.28ms at 12 rooms. It is the one cost that grows with
## how big the floor is rather than with what is near the viewer, which is why
## floors could not be made bigger until it was gone.
var _near_segments: PackedVector2Array = PackedVector2Array()
var _lights: Array[LightSource] = []

## The lights that could reach anything this viewer can see, worked out once per
## update, and how far the viewer could possibly see when it was.
##
## A light reaches only what is closer to it than its radius, so a point within
## sight of the origin can only be lit by a light nearer the origin than sight plus
## that light's radius. Asking the rest is asking a question whose answer is
## already known, and on a floor of forty eight rooms it was most of the asking:
## every sample point of every creature and every cell of map memory was tested
## against every torch on the floor.
var _lights_in_view: Array[LightSource] = []
var _sight_bound: float = 0.0

var _polygon: PackedVector2Array = PackedVector2Array()
var _display_polygon: PackedVector2Array = PackedVector2Array()
var _angles: PackedFloat64Array = PackedFloat64Array()


## Recomputes the field. Call when the viewer moves, a door changes, or a light
## is lit or put out.
##
## [param solids] are the rectangles behind [param segments], for walls and shut
## doors. They change only what is drawn; see [method get_display_polygon].
func update(
	origin: Vector2,
	profile: VisionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource],
	solids: Array[Rect2] = []
) -> void:
	_origin = origin
	_profile = profile
	_segments = segments
	_lights = lights
	_near_segments = Occlusion.cull_to_radius(origin, segments, _lighting_reach())
	_sight_bound = _furthest_sight()
	# Burning or not: a light put out and lit again between updates is still the
	# light it was, and [method LightSource.level_at] asks whether it burns.
	_lights_in_view = []
	for light in lights:
		if light.position.distance_to(origin) < _sight_bound + light.radius:
			_lights_in_view.append(light)

	# Lights and segments are assigned first because how far this viewer can see
	# depends on how much light it is standing in, and that cannot be measured
	# until there is something to measure it against.
	_polygon = VisibilityPolygon.compute(origin, segments, effective_view_distance())
	_angles = VisibilityPolygon.sweep_angles(origin, _polygon)
	_display_polygon = WallReveal.extend(origin, _polygon, solids)


## How far the viewer can see right now, after light sensitivity.
##
## Being dazzled shortens sight rather than blanking it. A blinded player who
## cannot see their own feet has no way to walk out of the light that blinded
## them, which turns a tradeoff into a trap.
func effective_view_distance() -> float:
	if _profile == null:
		return 0.0
	if not is_viewer_dazzled():
		return _profile.view_distance
	return _profile.view_distance * maxf(0.0, _profile.dazzled_view_multiplier)


## The region within line of sight. Empty before the first [method update].
func get_polygon() -> PackedVector2Array:
	return _polygon


## The region to leave undarkened on screen: line of sight, plus the depth of any
## wall or shut door a sight line ends on.
##
## For drawing only. Nothing may decide what the viewer knows from this, because
## it deliberately covers ground the viewer cannot see into. [method get_polygon]
## is the one that answers what is in sight.
func get_display_polygon() -> PackedVector2Array:
	return _display_polygon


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
	return VisibilityPolygon.contains_in_sweep(_origin, _polygon, _angles, point)


## Whether [param point] is lit, or close enough for dark vision.
func is_point_revealed(point: Vector2) -> bool:
	if _profile == null:
		return false
	var dark_sight: float = effective_dark_vision_radius()
	var distance: float = _origin.distance_to(point)
	if dark_sight > 0.0 and distance <= dark_sight:
		return true
	var lights: Array[LightSource] = _lights_in_view if distance <= _sight_bound else _lights
	return LightField.is_lit(point, lights, _near_segments)


## How far the viewer sees with no light at all right now: an organ's dark vision
## or adjusted eyes, whichever reaches further. They do not add; an eye that
## already sees in the dark gains nothing from adjusting to it.
func effective_dark_vision_radius() -> float:
	if _profile == null:
		return 0.0
	return maxf(_profile.dark_vision_radius, adapted_dark_sight)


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
	return LightField.level_at(point, _lights, _near_segments)


## Whether the viewer is standing in light bright enough to impair it.
## Phase 7 uses this for the Eye of Cthulhu drawback.
##
## Only lights that [member LightSource.dazzles] count. The viewer's own glow is
## not something it can step out of.
func is_viewer_dazzled() -> bool:
	if _profile == null or _profile.light_sensitivity_threshold <= 0.0:
		return false
	return light_on_viewer() > _profile.light_sensitivity_threshold


## Whether the viewer stands in complete darkness: no light reaches them but
## their own glow. The condition for eyes to adjust.
func is_viewer_in_darkness() -> bool:
	return light_on_viewer() <= LightField.LIT_THRESHOLD


## Brightness reaching the viewer from every light but their own glow.
func light_on_viewer() -> float:
	var outside: Array[LightSource] = []
	for light in _lights:
		if light.dazzles:
			outside.append(light)
	return LightField.level_at(_origin, outside, _near_segments)


## How far from the origin a lighting ray can reach, which is what
## [member _near_segments] is culled to.
##
## Taken from the profile rather than from [method effective_view_distance],
## because that asks whether the viewer is dazzled, which asks how much light
## reaches them, which is the question this is being worked out to answer. The
## unreduced distance is an upper bound on the reduced one either way, and a
## radius that is too generous only costs a little speed.
func _lighting_reach() -> float:
	var widest: float = 0.0
	for light in _lights:
		widest = maxf(widest, light.radius)
	return _furthest_sight() + widest


## The furthest this viewer could see, dazzled or not, by light or without it: an
## upper bound on every distance [method is_point_visible] can say yes at.
func _furthest_sight() -> float:
	var sight: float = effective_dark_vision_radius()
	if _profile != null:
		var dazzled: float = _profile.view_distance * maxf(0.0, _profile.dazzled_view_multiplier)
		sight = maxf(sight, maxf(_profile.view_distance, dazzled))
	return sight
