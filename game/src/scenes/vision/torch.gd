class_name Torch
extends Node2D
## A light the player can carry, place, and put out.
##
## Owns two things that must stay in step: a [PointLight2D] that decides how the
## light looks, and a [LightSource] that decides what it lets the player know.
## Keeping both here means a torch cannot be bright on screen while the game
## treats its room as dark, or the reverse.
##
## Putting a torch out is immediate and total. The design bible makes a torch a
## tradeoff rather than a pure upgrade: it shows you the room and it shows the
## room where you are, so being able to kill it instantly is the point.

## Emitted when the torch is lit or put out.
signal lit_changed(lit: bool)

## How far the light reaches, in pixels.
@export_range(8.0, 400.0, 1.0) var radius: float = 78.0:
	set(value):
		radius = value
		_sync_light()

## Whether the torch is currently burning.
@export var lit: bool = true:
	set(value):
		if lit == value:
			return
		lit = value
		_sync_light()
		lit_changed.emit(lit)

## Warm orange, per the art direction. Magical light uses distinct colours with
## their own gameplay meanings.
@export var colour: Color = Color(1.0, 0.72, 0.38)

## Brightness multiplier.
@export_range(0.0, 4.0, 0.05) var energy: float = 1.15

## Fraction of the radius that stays fully bright, giving the tight readable
## centre the art direction asks for instead of a smooth wash.
@export_range(0.0, 1.0, 0.01) var core_ratio: float = 0.42

## Irregular flicker, so torchlight does not read as a clean circle.
@export var flicker: bool = true

## How far the flicker swings the brightness.
@export_range(0.0, 0.5, 0.01) var flicker_depth: float = 0.09

var _source: LightSource = LightSource.new()
var _controller: VisibilityController = null
var _light: PointLight2D = null
var _flicker_phase: float = 0.0
var _last_position: Vector2 = Vector2(INF, INF)


func _ready() -> void:
	_light = get_node_or_null("Light") as PointLight2D
	# Each torch flickers on its own phase, so a room of them does not pulse in
	# unison. Deterministic in the seed, not the wall clock.
	_flicker_phase = float(DeterministicRng.fnv1a_64(str(get_path())) % 1000) * 0.01

	_controller = VisibilityController.find(self)
	if _controller != null:
		_controller.add_light(self, _source)
	_sync_light()


func _exit_tree() -> void:
	if _controller != null:
		_controller.remove_light(self)


func _process(delta: float) -> void:
	if global_position.distance_to(_last_position) > 0.5:
		_sync_light()
	if flicker and lit and _light != null:
		_flicker_phase += delta
		_light.energy = (
			energy
			* (
				1.0
				+ sin(_flicker_phase * 7.3) * flicker_depth * 0.6
				+ sin(_flicker_phase * 13.1) * flicker_depth * 0.4
			)
		)


## Puts the torch out, or lights it again.
func toggle() -> void:
	lit = not lit


## The underlying light data, for tests and for Phase 4 enemy perception.
func get_light_source() -> LightSource:
	return _source


func _sync_light() -> void:
	_last_position = global_position
	_source.position = global_position
	_source.radius = radius
	_source.enabled = lit
	_source.core_ratio = core_ratio
	_source.intensity = energy

	if _light != null:
		_light.enabled = lit
		_light.color = colour
		_light.energy = energy
		# The engine light is sized to match the data radius exactly, so the lit
		# area on screen is the area the game treats as revealed.
		if _light.texture != null and _light.texture.get_width() > 0:
			_light.texture_scale = (radius * 2.0) / float(_light.texture.get_width())

	if _controller != null:
		_controller.mark_lights_dirty()
