class_name VisibilityController
extends Node2D
## Owns darkness for one level.
##
## Every wall, door, light and concealable entity registers here. Once per frame
## this recomputes a single [VisionField] and drives three things from it:
##
## 1. the black overlay that masks the screen,
## 2. whether each concealable entity is allowed to be drawn at all,
## 3. what gets written into map memory.
##
## All three come from the same sweep. Computing them separately would let the
## picture and the game's idea of what the player knows drift apart, and a
## client that draws black while still holding live enemy positions is the
## wallhack that Phase 11 multiplayer would inherit. The overlay alone carries
## sight lines on through the wall they end on, so walls are drawn; that extra
## ground is only ever the inside of a solid.
##
## This is a level node, not an autoload. Darkness belongs to a dungeon
## instance, and the architecture keeps autoloads to a small set of global
## services.

## Emitted after each recompute, for overlays and debug views.
signal field_updated(field: VisionField)

## Group used by child components to find the controller without a hard path.
const GROUP: String = "visibility_controller"

## The meta a node names the controller of everything beneath it by, where a scene holds more
## than one: an instance server runs several floors at once, each with its own (decision 0055).
const SCOPE: StringName = &"visibility_controller"

## The viewer must move at least this far before the polygon is rebuilt. The
## sweep is the most expensive thing in the frame and sub pixel movement cannot
## change what is visible.
const RECOMPUTE_DISTANCE: float = 2.0

## How far the viewer must move before map memory takes in what they can see again, in
## pixels: half a memory cell. Memory is a record of where the player has been, and taking
## it in on every two pixel step asked about every unlit tile in sight on every one.
const MEMORY_STEP: float = 16.0

## Brightness of the personal glow. Deliberately weak: the art direction allows
## the actor to keep a readable silhouette and immediately forbids that glow
## from revealing the surrounding room.
const GLOW_ENERGY: float = 0.55

## Brightness of the light dark vision draws with. Enough to read a room by and
## no more: the organ is sight, not illumination.
const DARK_VISION_ENERGY: float = 0.78

## Colour of that light. Cold and colourless against the warm orange of every
## torch, so a player can always tell which of the two is keeping them alive.
const DARK_VISION_COLOUR: Color = Color(0.62, 0.70, 0.78)

@export var vision_profile: VisionProfile

## Records where the viewer has been. Turn off for scenes that should not
## accumulate memory, such as a menu backdrop.
@export var track_explored: bool = true

var _field: VisionField = VisionField.new()
var _explored: ExploredMap = ExploredMap.new()
var _viewer: Node2D = null

var _blockers: Dictionary = {}
var _solids: Dictionary = {}
var _lights: Dictionary = {}
var _concealables: Array[Concealable] = []

var _segments: PackedVector2Array = PackedVector2Array()
var _solid_list: Array[Rect2] = []
var _light_list: Array[LightSource] = []
var _segments_dirty: bool = true
var _lights_dirty: bool = true

## Whether the field must be swept again: a door opened or shut, a light lit or put out.
##
## Kept apart from the two flags above, which only say the cached lists are out of date.
## Creatures ask for those lists every tick, and asking rebuilds them, so while the field
## read the list flags a creature's question cleared them first. A door opened by a
## player standing still then showed nothing through it until they stepped, and a torch
## put out went on counting as lit for concealment until they moved.
var _field_dirty: bool = true
var _last_origin: Vector2 = Vector2(INF, INF)
## Where map memory last took in what was in sight.
var _remembered_at: Vector2 = Vector2(INF, INF)
## Counts every time the walls change, so the field keeps what each light can see for as
## long as the walls are the ones it was worked out against.
var _walls_version: int = 0
## The walls bucketed by where they are, made again when they change, for those that ask only
## after the walls near them.
var _wall_grid: WallGrid = null
var _wall_grid_version: int = -1
var _glow_source: LightSource = null
var _glow_light: PointLight2D = null

## Renders what dark vision lets the viewer see.
##
## Deliberately a [PointLight2D] and nothing else. The personal glow is also a
## [LightSource], which is how creatures can notice you standing in it; dark
## vision must never be, because it is an eye rather than a lamp. An organ that
## lit you up for every skeleton in the room would be a liability sold as an
## advantage, and no test of the vision field would ever have noticed.
var _dark_vision_light: PointLight2D = null

## How far adjusted eyes see in darkness, as last reported. See
## [method set_adapted_dark_sight].
var _adapted_dark_sight: float = 0.0


## Returns the controller governing [param node], or [code]null[/code]: the one something above
## it names ([constant SCOPE]), as the floor it is on does in an instance, or else the scene's.
static func find(node: Node) -> VisibilityController:
	var scope: Node = node
	while scope != null:
		if scope.has_meta(SCOPE):
			# Read as a Variant first: one freed with its floor must not be cast.
			var named: Variant = scope.get_meta(SCOPE)
			if is_instance_valid(named):
				return named as VisibilityController
		scope = scope.get_parent()
	return node.get_tree().get_first_node_in_group(GROUP) as VisibilityController


func _ready() -> void:
	add_to_group(GROUP)
	if vision_profile == null:
		vision_profile = VisionProfile.new()
		Log.warn("Visibility", "no VisionProfile assigned, using defaults")
	_build_personal_glow()
	_build_dark_vision()


## Replaces the profile and rebuilds the lights that depend on it.
##
## Assigning [member vision_profile] directly after ready is not enough: the glow
## and the dark vision light are built once from its numbers, so a surgery
## performed after this node was ready would change what the game admits the
## viewer knows while leaving the screen exactly as it was.
func apply_vision_profile(profile: VisionProfile) -> void:
	if profile == null:
		return
	vision_profile = profile

	if _glow_light != null:
		_glow_light.queue_free()
		_glow_light = null
	_lights.erase(self)
	_glow_source = null

	if _dark_vision_light != null:
		_dark_vision_light.queue_free()
		_dark_vision_light = null

	_build_personal_glow()
	_build_dark_vision()
	_lights_dirty = true
	_field_dirty = true


## Sets how far the viewer's adjusted eyes see in complete darkness, in pixels.
##
## Reported by the viewer's [DarkSightSense] as their eyes adjust. Zero when they
## see nothing beyond their own glow. Changes what counts as revealed and draws it
## with the dark vision light; never registers a [LightSource].
func set_adapted_dark_sight(radius: float) -> void:
	radius = maxf(0.0, radius)
	if is_equal_approx(radius, _adapted_dark_sight):
		return
	_adapted_dark_sight = radius
	_field.adapted_dark_sight = radius
	_build_dark_vision()


## How far the viewer's adjusted eyes currently see in darkness.
## Where the viewer sees from, standing at [param at]: there, unless that is inside stone, as
## it is for a delver climbing a ladder over a wall. Eyes cannot see out of the middle of a
## wall, and every line from inside one is blocked, which would black out the whole floor; so
## they see from where they last were outside it until they come out the other side.
func sight_origin(at: Vector2) -> Vector2:
	_rebuild_segments()
	for solid in _solid_list:
		if solid.has_point(at):
			return _last_origin if _last_origin.is_finite() else at
	return at


## Whether [param point] is inside a wall or a shut door.
func is_inside_stone(point: Vector2) -> bool:
	_rebuild_segments()
	for solid in _solid_list:
		if solid.has_point(point):
			return true
	return false


func get_adapted_dark_sight() -> float:
	return _adapted_dark_sight


func _process(_delta: float) -> void:
	if _viewer == null:
		return

	var origin: Vector2 = sight_origin(_viewer.global_position)
	_move_personal_glow(origin)
	var moved: bool = origin.distance_to(_last_origin) >= RECOMPUTE_DISTANCE
	if not (moved or _field_dirty):
		# Lights can be extinguished without the geometry changing, so the
		# concealment pass still runs on a cached polygon.
		_apply_concealment()
		return

	_rebuild_segments()
	_rebuild_lights()
	# Something other than a step changed what can be seen: a door or a light.
	var changed: bool = _field_dirty
	_field_dirty = false
	_last_origin = origin

	_field.update(origin, vision_profile, _segments, _light_list, _solid_list, _walls_version)
	if track_explored and (changed or origin.distance_to(_remembered_at) >= MEMORY_STEP):
		# Only what was lit, or seen by eyes that need no light. The map drawn from
		# this memory would otherwise show the walls of every dark room glimpsed
		# through a doorway.
		_explored.mark_polygon(_field.get_polygon(), _field.is_point_revealed)
		_remembered_at = origin

	_apply_concealment()
	field_updated.emit(_field)


## The current field. Never null, but reveals nothing until a viewer is set.
func get_field() -> VisionField:
	return _field


## Map memory accumulated so far.
func get_explored_map() -> ExploredMap:
	return _explored


## The occluding geometry currently registered, as a flat array of point pairs.
## Used by the debug overlay, so a wall that was never registered shows up as a
## missing line rather than as silently transparent.
func get_segments() -> PackedVector2Array:
	_rebuild_segments()
	return _segments


## Counts every change to the walls, so a [VisionField] fed [method get_segments] can keep what
## each light sees while the count stays the same. An instance server works out a field for
## each player against the one floor this controller keeps (decision 0053).
func get_walls_version() -> int:
	_rebuild_segments()
	return _walls_version


## The walls within [param radius] of [param point]: every one that can stand between it and
## anything that near, found without measuring every wall on the floor. A creature asks this many
## times a second for each player it looks for; on a floor of forty-eight rooms the whole list is
## thousands of walls (decision 0059).
func get_segments_near(point: Vector2, radius: float) -> PackedVector2Array:
	_rebuild_segments()
	if _wall_grid == null or _wall_grid_version != _walls_version:
		_wall_grid = WallGrid.of(_segments)
		_wall_grid_version = _walls_version
	return _wall_grid.near(point, radius)


## Every light currently burning on this floor.
##
## Creatures need this to judge whether a point is lit, exactly as the player's
## field does. A creature that could see an unlit target the player cannot would
## be receiving impossible information.
func get_lights() -> Array[LightSource]:
	_rebuild_lights()
	return _light_list


## Whose eyes the level is seen through, or [code]null[/code].
func get_viewer() -> Node2D:
	return _viewer


## Sets whose eyes the level is seen through.
func set_viewer(viewer: Node2D) -> void:
	_viewer = viewer
	_last_origin = Vector2(INF, INF)


## Registers occluding geometry for [param owner_node].
##
## [param segments] is a flat array of point pairs. Passing an empty array
## removes the blocker, which is how an opening door stops blocking sight.
##
## [param solids] are the rectangles those segments outline, if they outline any.
## They let the screen show the wall a sight line ends on rather than painting it
## black, and they never change what the viewer is judged to see.
func set_blocker(owner_node: Node, segments: PackedVector2Array, solids: Array[Rect2] = []) -> void:
	if segments.is_empty():
		_blockers.erase(owner_node)
		_solids.erase(owner_node)
	else:
		_blockers[owner_node] = segments
		if solids.is_empty():
			_solids.erase(owner_node)
		else:
			_solids[owner_node] = solids
	_segments_dirty = true
	_field_dirty = true


## Removes any geometry registered by [param owner_node].
func clear_blocker(owner_node: Node) -> void:
	_solids.erase(owner_node)
	if _blockers.erase(owner_node):
		_segments_dirty = true
		_field_dirty = true


## Registers a light. The same [LightSource] instance is kept, so changing its
## position or [member LightSource.enabled] takes effect without re-registering.
func add_light(owner_node: Node, light: LightSource) -> void:
	_lights[owner_node] = light
	_lights_dirty = true
	_field_dirty = true


## Removes a light.
func remove_light(owner_node: Node) -> void:
	if _lights.erase(owner_node):
		_lights_dirty = true
		_field_dirty = true


## Registers an entity that must be hidden when it cannot be seen.
func add_concealable(concealable: Concealable) -> void:
	if not _concealables.has(concealable):
		_concealables.append(concealable)


## Stops tracking an entity.
func remove_concealable(concealable: Concealable) -> void:
	_concealables.erase(concealable)


## Forces a rebuild. Used when a light moves with its carrier.
func mark_lights_dirty() -> void:
	_lights_dirty = true
	_field_dirty = true


## Creates the faint light that keeps the actor's own silhouette readable.
##
## The art direction allows this and then limits it in the same breath: it must
## not reveal the surrounding room. It is a couple of pixels wider than the body
## and nothing more, and a profile can switch it off entirely with a radius of
## zero.
func _build_personal_glow() -> void:
	if vision_profile.personal_glow_radius <= 0.0:
		return

	_glow_source = LightSource.new(Vector2.ZERO, vision_profile.personal_glow_radius)
	_glow_source.intensity = GLOW_ENERGY
	# It sits on the viewer, so a light sensitive organ would never be out of it.
	_glow_source.dazzles = false
	_lights[self] = _glow_source
	_lights_dirty = true
	_field_dirty = true

	# Drawn and stood at a height like every other light, or it would light only the
	# edges of a body that happen to face it and leave the rest of the silhouette it
	# exists to keep readable in the dark.
	var texture: Texture2D = LightFalloff.texture(_glow_source.core_ratio)
	_glow_light = PointLight2D.new()
	_glow_light.texture = texture
	_glow_light.energy = LightFalloff.energy_for(GLOW_ENERGY)
	_glow_light.height = LightFalloff.height_for(vision_profile.personal_glow_radius)
	_glow_light.texture_scale = (vision_profile.personal_glow_radius * 2.0) / texture.get_width()
	add_child(_glow_light)


## Creates the light that draws what dark vision reveals.
##
## [VisionField] already treats everything inside the radius as revealed, which
## is what stops entities being concealed. That half is invisible on screen: an
## unlit room renders black because no light is falling on it, not because the
## game refuses to admit it is there. Without this, an organ granting sight in
## complete darkness would show the player a black screen with creatures
## standing in it.
##
## Not registered as a [LightSource], so it reveals the room to its owner and
## nobody else.
##
## Sized to whichever reaches further, an organ's dark vision or eyes that have
## adjusted to the dark, and removed when neither sees anything. Rebuilt as the
## adjustment grows, which is only a rescale: the sight polygon does not change
## with it, so no sweep is repeated.
func _build_dark_vision() -> void:
	var radius: float = maxf(vision_profile.dark_vision_radius, _adapted_dark_sight)
	if radius <= 0.0:
		if _dark_vision_light != null:
			_dark_vision_light.queue_free()
			_dark_vision_light = null
		return

	var texture: Texture2D = LightFalloff.texture()
	if _dark_vision_light == null:
		_dark_vision_light = PointLight2D.new()
		_dark_vision_light.texture = texture
		_dark_vision_light.energy = LightFalloff.energy_for(DARK_VISION_ENERGY)
		# Cold and dim, so seeing in the dark never looks like standing in
		# torchlight and a player can always tell which one is keeping them alive.
		_dark_vision_light.color = DARK_VISION_COLOUR
		add_child(_dark_vision_light)
		if _viewer != null:
			_dark_vision_light.global_position = _viewer.global_position
	_dark_vision_light.texture_scale = (radius * 2.0) / texture.get_width()
	_dark_vision_light.height = LightFalloff.height_for(radius)


func _move_personal_glow(origin: Vector2) -> void:
	if _dark_vision_light != null:
		_dark_vision_light.global_position = origin
	if _glow_source == null:
		return
	_glow_source.position = origin
	if _glow_light != null:
		_glow_light.global_position = origin


func _rebuild_segments() -> void:
	if not _segments_dirty:
		return
	_segments = PackedVector2Array()
	_solid_list = []
	_walls_version += 1
	# Untyped: an owner freed without clearing its blocker, as a wall body can be, cannot
	# be put in a variable typed as a node, and the error would stop this halfway, leaving
	# out every wall after it.
	for owner_node: Variant in _blockers.keys():
		if is_instance_valid(owner_node):
			_segments.append_array(_blockers[owner_node])
			if _solids.has(owner_node):
				_solid_list.append_array(_solids[owner_node])
		else:
			_blockers.erase(owner_node)
			_solids.erase(owner_node)
	_segments_dirty = false


func _rebuild_lights() -> void:
	if not _lights_dirty:
		return
	_light_list = []
	# Untyped for the same reason as the blockers.
	for owner_node: Variant in _lights.keys():
		if is_instance_valid(owner_node):
			_light_list.append(_lights[owner_node])
		else:
			_lights.erase(owner_node)
	_lights_dirty = false


func _apply_concealment() -> void:
	var index: int = _concealables.size() - 1
	while index >= 0:
		var concealable: Concealable = _concealables[index]
		if not is_instance_valid(concealable):
			_concealables.remove_at(index)
		else:
			concealable.apply_visibility(
				_field.is_any_point_visible(concealable.get_sample_points())
			)
		index -= 1
