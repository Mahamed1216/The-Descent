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
## All three read the same polygon. Computing them separately would let the
## picture and the game's idea of what the player knows drift apart, and a
## client that draws black while still holding live enemy positions is the
## wallhack that Phase 11 multiplayer would inherit.
##
## This is a level node, not an autoload. Darkness belongs to a dungeon
## instance, and the architecture keeps autoloads to a small set of global
## services.

## Emitted after each recompute, for overlays and debug views.
signal field_updated(field: VisionField)

## Group used by child components to find the controller without a hard path.
const GROUP: String = "visibility_controller"

## The viewer must move at least this far before the polygon is rebuilt. The
## sweep is the most expensive thing in the frame and sub pixel movement cannot
## change what is visible.
const RECOMPUTE_DISTANCE: float = 1.0

## Falloff texture shared by the personal glow and by torches.
const GLOW_TEXTURE: String = "res://src/resources/vision/torch_light_gradient.tres"

## Brightness of the personal glow. Deliberately weak: the art direction allows
## the actor to keep a readable silhouette and immediately forbids that glow
## from revealing the surrounding room.
const GLOW_ENERGY: float = 0.55

@export var vision_profile: VisionProfile

## Records where the viewer has been. Turn off for scenes that should not
## accumulate memory, such as a menu backdrop.
@export var track_explored: bool = true

var _field: VisionField = VisionField.new()
var _explored: ExploredMap = ExploredMap.new()
var _viewer: Node2D = null

var _blockers: Dictionary = {}
var _lights: Dictionary = {}
var _concealables: Array[Concealable] = []

var _segments: PackedVector2Array = PackedVector2Array()
var _light_list: Array[LightSource] = []
var _segments_dirty: bool = true
var _lights_dirty: bool = true
var _last_origin: Vector2 = Vector2(INF, INF)
var _glow_source: LightSource = null
var _glow_light: PointLight2D = null


## Returns the controller governing [param node], or [code]null[/code].
static func find(node: Node) -> VisibilityController:
	return node.get_tree().get_first_node_in_group(GROUP) as VisibilityController


func _ready() -> void:
	add_to_group(GROUP)
	if vision_profile == null:
		vision_profile = VisionProfile.new()
		Log.warn("Visibility", "no VisionProfile assigned, using defaults")
	_build_personal_glow()


func _process(_delta: float) -> void:
	if _viewer == null:
		return

	var origin: Vector2 = _viewer.global_position
	_move_personal_glow(origin)
	var moved: bool = origin.distance_to(_last_origin) >= RECOMPUTE_DISTANCE
	if not (moved or _segments_dirty or _lights_dirty):
		# Lights can be extinguished without the geometry changing, so the
		# concealment pass still runs on a cached polygon.
		_apply_concealment()
		return

	_rebuild_segments()
	_rebuild_lights()
	_last_origin = origin

	_field.update(origin, vision_profile, _segments, _light_list)
	if track_explored:
		_explored.mark_polygon(_field.get_polygon())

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


## Every light currently burning on this floor.
##
## Creatures need this to judge whether a point is lit, exactly as the player's
## field does. A creature that could see an unlit target the player cannot would
## be receiving impossible information.
func get_lights() -> Array[LightSource]:
	_rebuild_lights()
	return _light_list


## Sets whose eyes the level is seen through.
func set_viewer(viewer: Node2D) -> void:
	_viewer = viewer
	_last_origin = Vector2(INF, INF)


## Registers occluding geometry for [param owner_node].
##
## [param segments] is a flat array of point pairs. Passing an empty array
## removes the blocker, which is how an opening door stops blocking sight.
func set_blocker(owner_node: Node, segments: PackedVector2Array) -> void:
	if segments.is_empty():
		_blockers.erase(owner_node)
	else:
		_blockers[owner_node] = segments
	_segments_dirty = true


## Removes any geometry registered by [param owner_node].
func clear_blocker(owner_node: Node) -> void:
	if _blockers.erase(owner_node):
		_segments_dirty = true


## Registers a light. The same [LightSource] instance is kept, so changing its
## position or [member LightSource.enabled] takes effect without re-registering.
func add_light(owner_node: Node, light: LightSource) -> void:
	_lights[owner_node] = light
	_lights_dirty = true


## Removes a light.
func remove_light(owner_node: Node) -> void:
	if _lights.erase(owner_node):
		_lights_dirty = true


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
	_lights[self] = _glow_source
	_lights_dirty = true

	var texture: Texture2D = load(GLOW_TEXTURE) as Texture2D
	if texture == null or texture.get_width() <= 0:
		return

	_glow_light = PointLight2D.new()
	_glow_light.texture = texture
	_glow_light.energy = GLOW_ENERGY
	_glow_light.texture_scale = (vision_profile.personal_glow_radius * 2.0) / texture.get_width()
	add_child(_glow_light)


func _move_personal_glow(origin: Vector2) -> void:
	if _glow_source == null:
		return
	_glow_source.position = origin
	if _glow_light != null:
		_glow_light.global_position = origin


func _rebuild_segments() -> void:
	if not _segments_dirty:
		return
	_segments = PackedVector2Array()
	for owner_node: Node in _blockers.keys():
		if is_instance_valid(owner_node):
			_segments.append_array(_blockers[owner_node])
		else:
			_blockers.erase(owner_node)
	_segments_dirty = false


func _rebuild_lights() -> void:
	if not _lights_dirty:
		return
	_light_list = []
	for owner_node: Node in _lights.keys():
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
