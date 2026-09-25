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

## Where a carried flame is drawn relative to the torch node, which the player holds
## at chest height: the top left of the flame's art, held out beside the head.
##
## Held out, not in front. Drawn centred on the torch node the flame covered the
## body from the belt to the chin, which on a character drawn from above is most of
## the character. Only the art moves: the light stays on the torch node, so what it
## lights and what the game reveals are exactly where they were.
const CARRIED_FLAME_OFFSET: Vector2 = Vector2(10.0, -48.0)

## How far the light reaches, in pixels.
@export_range(8.0, 800.0, 1.0) var radius: float = 312.0:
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
##
## A setter, like [member radius], because the carried light is driven by
## whichever [LightItem] is equipped. Without one a lantern would report its own
## colour while still burning exactly like the torch it replaced.
@export var colour: Color = Color(1.0, 0.72, 0.48):
	set(value):
		colour = value
		_sync_light()

## Brightness multiplier.
@export_range(0.0, 4.0, 0.05) var energy: float = 1.15:
	set(value):
		energy = value
		_sync_light()

## Fraction of the radius that stays fully bright, giving the tight readable
## centre the art direction asks for instead of a smooth wash.
@export_range(0.0, 1.0, 0.01) var core_ratio: float = 0.42

## Irregular flicker, so torchlight does not read as a clean circle.
@export var flicker: bool = true

## Which fixture from [FixturePainter] holds this fire: a brazier standing in a
## room, a bracket on a wall, or nothing at all for a torch in somebody's hand,
## which is drawn by whoever is carrying it.
##
## The flame that goes with it is drawn only while the fire burns. A painted flame
## on a dead brazier would promise light that is not there, and in this game a
## player reads a room by exactly that.
@export var fixture: StringName = &""

## The fire a torch shows when nothing is holding it but a hand.
##
## The sconce's flame rather than a brazier's: a brazier is a bowl of fire and
## this is the end of a stick.
@export var carried_flame: StringName = &"sconce_flame"

## How far the flicker swings the brightness.
@export_range(0.0, 0.5, 0.01) var flicker_depth: float = 0.09

var _source: LightSource = LightSource.new()
var _controller: VisibilityController = null
var _light: PointLight2D = null
var _visual: Node2D = null
var _flicker_phase: float = 0.0
var _last_position: Vector2 = Vector2(INF, INF)


## Registered here rather than in [method _ready], because a light changes hands
## by being reparented.
##
## Picking a torch up, putting it down and being handed one at the start of a run
## all take the node out of the tree and put it back, and `_ready` runs once.
## Registering there left the carried torch lighting the screen while the game
## held no light for it at all: the engine light still drew its circle, and inside
## that circle creatures and loot stayed hidden, because everything that asks
## whether a point is lit asks this list.
func _enter_tree() -> void:
	_controller = VisibilityController.find(self)
	if _controller != null:
		_controller.add_light(self, _source)
		_controller.mark_lights_dirty()


func _ready() -> void:
	_light = get_node_or_null("Light") as PointLight2D
	# Each torch flickers on its own phase, so a room of them does not pulse in
	# unison. Deterministic in the seed, not the wall clock.
	_flicker_phase = float(DeterministicRng.fnv1a_64(str(get_path())) % 1000) * 0.01

	_visual = get_node_or_null("Visual") as Node2D
	if _visual != null:
		_visual.draw.connect(_on_visual_draw)
		lit_changed.connect(func(_burning: bool) -> void: _visual.queue_redraw())
		_visual.queue_redraw()
	_sync_light()


## What this light shows: the thing that holds the fire, and the fire itself only
## while it burns.
##
## A carried torch has no bracket and no brazier, but it does have a flame. It
## used to show nothing at all, which made the light in the player's hand the
## one light in the game with nothing to look at: putting it out changed how
## much of the room could be seen and altered nothing on the character, so it
## read as the room's own light going out rather than as your torch.
func drawn_fixtures() -> Array[StringName]:
	var drawn: Array[StringName] = []
	if fixture == &"":
		# Built rather than returned as a literal: an inline array is untyped, and
		# a caller that asked for an Array[StringName] would be handed a plain
		# Array and fail on assignment rather than here.
		if lit and carried_flame != &"":
			drawn.append(carried_flame)
		return drawn

	drawn.append(fixture)
	var flame: StringName = FixturePainter.flame_of(fixture)
	if lit and flame != &"":
		drawn.append(flame)
	return drawn


func _on_visual_draw() -> void:
	for kind in drawn_fixtures():
		# A flame in a hand is placed by the hand, not by the bracket it would
		# otherwise hang from, so it is drawn at its own offset rather than the
		# one the painter keeps for a wall.
		if fixture == &"":
			var size: Vector2 = Vector2(FixturePainter.region_of(kind).size)
			FixtureArt.draw_in(_visual, kind, Rect2(CARRIED_FLAME_OFFSET, size))
		else:
			FixtureArt.draw(_visual, kind)


func _exit_tree() -> void:
	if _controller != null:
		_controller.remove_light(self)


func _process(delta: float) -> void:
	if global_position.distance_to(_last_position) > 0.5:
		_sync_light()
	if flicker and lit and _light != null:
		_flicker_phase += delta
		_light.energy = LightFalloff.energy_for(
			(
				energy
				* (
					1.0
					+ sin(_flicker_phase * 7.3) * flicker_depth * 0.6
					+ sin(_flicker_phase * 13.1) * flicker_depth * 0.4
				)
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
		_light.energy = LightFalloff.energy_for(energy)
		# Drawn in the falloff the game reveals by, and stood above the floor so that
		# normal mapped stone and bodies are lit on the side that faces the fire. The
		# texture allows for that height, so flat floor still lights exactly as the
		# rule says; see [LightFalloff].
		_light.texture = LightFalloff.texture(core_ratio)
		_light.height = LightFalloff.height_for(radius)
		# The engine light is sized to match the data radius exactly, so the lit
		# area on screen is the area the game treats as revealed.
		_light.texture_scale = (radius * 2.0) / float(_light.texture.get_width())

	if _controller != null:
		_controller.mark_lights_dirty()
