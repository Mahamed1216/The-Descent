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

## The most room a light takes in a hand, in pixels.
##
## A carried torch was once drawn as nothing but a brazier's worth of flame beside
## the head, twenty pixels by twenty eight on a delver sixty four tall: a bonfire
## on a stick nobody could see. It is drawn now as what it is, the item's own icon,
## small enough to sit in a fist, with a flame to match. Only the art is small: the
## light stays on the torch node, so what it lights and what the game reveals do
## not depend on how it is drawn.
const CARRIED_BOX: Vector2 = Vector2(12.0, 24.0)

## The flame on a carried torch, in pixels: the sconce's own flame at half size.
const CARRIED_FLAME_SIZE: Vector2 = Vector2(10.0, 14.0)

## How far down the torch's head the flame is set, in pixels, so it burns on the
## pitch rather than floating above it.
const CARRIED_FLAME_SINK: float = 4.0

## Where a hand closes round a carried light, as a fraction of its height up from
## the bottom: on the handle, with the butt showing below the fist.
const GRIP_HEIGHT: float = 0.3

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

## How much of its reach it keeps: one, unless it is carried into the Void's gloom, which
## swallows light; see [Gloom]. What the game reveals shrinks with what is drawn.
var gloom: float = 1.0:
	set(value):
		gloom = clampf(value, 0.05, 1.0)
		_sync_light()

## Which item is drawn in the hand while this is carried: the icon of the light
## that is equipped, set by whoever carries it.
var carried_icon: StringName = &"pitch_torch":
	set(value):
		carried_icon = value
		if _visual != null:
			_visual.queue_redraw()

## Where the hand holding this is, relative to the torch node: the point on the
## handle a fist closes round. Set by the carrier as they move.
var hand: Vector2 = Vector2(14.0, 2.0):
	set(value):
		if hand == value:
			return
		hand = value
		if _visual != null:
			_visual.queue_redraw()

## The carrier's own fingers, drawn back over the handle so the light is held rather
## than stood beside the hand: part of a frame of the carrier's sprite, where it goes
## relative to the torch node, and whether that frame is drawn mirrored.
var _fist_texture: Texture2D = null
var _fist_source: Rect2 = Rect2()
var _fist_place: Rect2 = Rect2()
var _fist_mirrored: bool = false
var _fist_smooth: bool = false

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


## Where the carried icon is drawn, relative to the torch node: fitted into
## [constant CARRIED_BOX], kept to its own proportions, and gripped by the hand at
## [constant GRIP_HEIGHT] up its handle.
func carried_rect() -> Rect2:
	var icon: Vector2 = Vector2(ItemPainter.region_of(carried_icon).size)
	if icon.x <= 0.0 or icon.y <= 0.0:
		return Rect2(hand, Vector2.ZERO)
	var fit: float = minf(CARRIED_BOX.x / icon.x, CARRIED_BOX.y / icon.y)
	var drawn: Vector2 = (icon * fit).round()
	var above: float = drawn.y - roundf(drawn.y * GRIP_HEIGHT)
	return Rect2(hand - Vector2(floorf(drawn.x * 0.5), above), drawn)


## Stands the light upright on the floor at [param floor_y], relative to the torch
## node, for a torch that has been set down: its butt on the stone, not a hand's
## height above it.
func stand_on(floor_y: float) -> void:
	clear_fist()
	var held: Rect2 = carried_rect()
	hand = Vector2(0.0, floor_y - (held.end.y - hand.y))


## Draws [param source] of [param texture] at [param place] over the handle, mirrored
## when [param mirrored]: the carrier's fingers, closing round it. [param smooth] when they
## come from a detailed sheet, which is drawn smoothly rather than pixel by pixel.
func set_fist(
	texture: Texture2D, source: Rect2, place: Rect2, mirrored: bool, smooth: bool = false
) -> void:
	if (
		texture == _fist_texture
		and source == _fist_source
		and place == _fist_place
		and mirrored == _fist_mirrored
		and smooth == _fist_smooth
	):
		return
	_fist_texture = texture
	_fist_source = source
	_fist_place = place
	_fist_mirrored = mirrored
	_fist_smooth = smooth
	if _visual != null:
		_visual.queue_redraw()


## Stops drawing fingers over the handle.
func clear_fist() -> void:
	if _fist_texture == null:
		return
	_fist_texture = null
	if _visual != null:
		_visual.queue_redraw()


## Whether fingers are drawn over the handle, for tests.
func has_fist() -> bool:
	return _fist_texture != null


## Where the flame of a carried torch burns, relative to the torch node: on the
## head of the torch, stretched a pixel or two by the flicker so it moves like fire.
func carried_flame_rect() -> Rect2:
	var held: Rect2 = carried_rect()
	var flame: Vector2 = CARRIED_FLAME_SIZE
	if flicker:
		flame.y += roundf(sin(_flicker_phase * 9.7) * 1.5)
	var bottom: float = held.position.y + CARRIED_FLAME_SINK
	return Rect2(Vector2(held.get_center().x - floorf(flame.x * 0.5), bottom - flame.y), flame)


func _on_visual_draw() -> void:
	if fixture == &"":
		# The light in a hand: the thing itself, lit or not, and its flame on top
		# only while it burns.
		ItemArt.draw(_visual, carried_icon, carried_rect())
		for kind in drawn_fixtures():
			FixtureArt.draw_in(_visual, kind, carried_flame_rect())
		if _fist_texture != null:
			# A rect of negative width is drawn mirrored in place, which is how the
			# sprite it came from is drawn when it faces west.
			var place: Rect2 = _fist_place
			if _fist_mirrored:
				place = Rect2(place.position, Vector2(-place.size.x, place.size.y))
			_visual.draw_texture_rect_region(_fist_texture, place, _fist_source)
			CardRecord.note(_visual, _fist_texture, place, _fist_source, Color.WHITE, _fist_smooth)
		return

	for kind in drawn_fixtures():
		FixtureArt.draw(_visual, kind)


func _exit_tree() -> void:
	if _controller != null:
		_controller.remove_light(self)


## Lights the floor its carrier is on now rather than the one it was carried from: a delver who
## goes down a floor in an instance takes their torch with them (decision 0055).
func rehome() -> void:
	if _controller != null:
		_controller.remove_light(self)
	_controller = VisibilityController.find(self)
	if _controller != null:
		_controller.add_light(self, _source)
		_controller.mark_lights_dirty()


func _process(delta: float) -> void:
	if global_position.distance_to(_last_position) > 0.5:
		_sync_light()
	if flicker and lit and fixture == &"" and _visual != null:
		# The small flame on a torch in the hand moves with the flicker.
		_visual.queue_redraw()
	if flicker and lit:
		_flicker_phase += delta
		if _light != null:
			_light.energy = LightFalloff.energy_for(energy * get_brightness())


## How brightly the fire is burning this frame, as a multiple of [member energy]: one for a
## steady light, and a little above or below it as a flame flickers.
##
## Asked by the 3D view, whose lights flicker with the torches they stand for.
func get_brightness() -> float:
	if not flicker or not lit:
		return 1.0
	return (
		1.0
		+ sin(_flicker_phase * 7.3) * flicker_depth * 0.6
		+ sin(_flicker_phase * 13.1) * flicker_depth * 0.4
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
	_source.radius = radius * gloom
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
		_light.height = LightFalloff.height_for(radius * gloom)
		# The engine light is sized to match the data radius exactly, so the lit
		# area on screen is the area the game treats as revealed.
		_light.texture_scale = (radius * gloom * 2.0) / float(_light.texture.get_width())

	if _controller != null:
		_controller.mark_lights_dirty()
