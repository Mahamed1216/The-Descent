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

## How far the viewer saw at the last update: with the origin and the walls unchanged, the polygon
## then stands as it was.
var _sight: float = -1.0

var _polygon: PackedVector2Array = PackedVector2Array()
var _display_polygon: PackedVector2Array = PackedVector2Array()
var _angles: PackedFloat64Array = PackedFloat64Array()

## What each light can see: the walls within its reach, sorted, by light. Made the first
## time a light is asked about and kept while it stands where it is and the walls stay as
## they are, which for a brazier is the whole floor, so deciding whether a point is lit is
## a line against a handful of walls rather than against every wall near the viewer.
## Thrown away whenever the walls change.
var _light_sight: Dictionary = {}
var _walls_version: int = -1

## The walls bucketed by where they are, made again only when they change, so the viewer
## and each light find the walls near them without measuring every wall on the floor.
var _grid: WallGrid = null


## Recomputes the field. Call when the viewer moves, a door changes, or a light
## is lit or put out.
##
## [param solids] are the rectangles behind [param segments], for walls and shut
## doors. They change only what is drawn; see [method get_display_polygon].
##
## [param walls_version] says whether [param segments] are the walls of the last update:
## the same number is the same walls, and what each light can see is kept. Left at -1,
## nothing is assumed and it is worked out again.
func update(
	origin: Vector2,
	profile: VisionProfile,
	segments: PackedVector2Array,
	lights: Array[LightSource],
	solids: Array[Rect2] = [],
	walls_version: int = -1
) -> void:
	var same_walls: bool = walls_version >= 0 and walls_version == _walls_version and _grid != null
	if not same_walls:
		_light_sight.clear()
		_grid = WallGrid.of(segments)
	var same_place: bool = same_walls and origin == _origin
	_walls_version = walls_version
	_origin = origin
	_profile = profile
	_segments = segments
	_lights = lights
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
	var sight: float = effective_view_distance()
	# Standing where it stood, among the same walls and seeing as far: what is in reach is what was.
	# An instance server looks for every player many times a second, most of them standing still.
	if same_place and sight == _sight and solids.is_empty() and not _polygon.is_empty():
		return
	_sight = sight
	_polygon = VisibilityPolygon.compute(origin, _grid.near(origin, sight), sight)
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
	# Lit is a total over the threshold, and no light takes anything away, so the first
	# lights that carry it past are the whole answer.
	var total: float = 0.0
	for light in lights:
		var contribution: float = light.level_at(point)
		if contribution <= 0.0 or not _sight_of(light).sees(point):
			continue
		total += contribution
		if total > LightField.LIT_THRESHOLD:
			return true
	return false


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
	return _level_at(point, _lights)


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
	return _level_at(_origin, outside)


## Total brightness at [param point] from each of [param lights] that can see it, as
## [method LightField.level_at] adds it up, asked through what each light can see.
func _level_at(point: Vector2, lights: Array[LightSource]) -> float:
	var total: float = 0.0
	for light in lights:
		var contribution: float = light.level_at(point)
		if contribution > 0.0 and _sight_of(light).sees(point):
			total += contribution
	return total


## The walls [param light] can see, sorted: kept from before while it has not moved and
## reaches no further, and made again when it has.
func _sight_of(light: LightSource) -> SightLines:
	var known: SightLines = _light_sight.get(light)
	if known == null or known.origin != light.position or known.reach < light.radius:
		var near: PackedVector2Array = (
			_segments if _grid == null else _grid.near(light.position, light.radius)
		)
		known = SightLines.around(light.position, near, light.radius)
		_light_sight[light] = known
	return known


## The furthest this viewer could see at the last update, dazzled or not, by light or without
## it: nothing further from its origin is ever visible.
func sight_bound() -> float:
	return _sight_bound


## The furthest this viewer could see, dazzled or not, by light or without it: an
## upper bound on every distance [method is_point_visible] can say yes at.
func _furthest_sight() -> float:
	var sight: float = effective_dark_vision_radius()
	if _profile != null:
		var dazzled: float = _profile.view_distance * maxf(0.0, _profile.dazzled_view_multiplier)
		sight = maxf(sight, maxf(_profile.view_distance, dazzled))
	return sight
