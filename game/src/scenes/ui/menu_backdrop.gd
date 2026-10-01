class_name MenuBackdrop
extends Node3D
## The crypt behind the main menu: a chamber of the game's own stone, lit by braziers and a
## pair of candelabra, with blood on the flagstones, seen by a camera that drifts slowly
## round it.
##
## Built from the same pieces as a floor, so the first thing a player sees is what the
## game looks like: [Architecture] for the stone, the world's materials and fire, and a
## [DressingView] for the blood and bones. There is no darkness system here to ask, so the
## mask is off, and the dark is simply wherever the lights do not reach.

## The chamber, in pixels: its walls, and a doorway north into the black. It has no south
## wall: its floor runs on towards the camera until the candlelight gives out, so the room
## fades into the dark instead of ending at an edge.
const WALLS: Array[Rect2] = [
	Rect2(0, 0, 256, 64),
	Rect2(384, 0, 256, 64),
	Rect2(0, 64, 64, 576),
	Rect2(576, 64, 64, 576),
]
const FLOORS: Array[Rect2] = [Rect2(64, 64, 512, 576), Rect2(256, 0, 128, 64)]

## Where the camera looks, in metres, and how it drifts: how far round each way, and how
## long one sweep takes.
const FOCUS: Vector3 = Vector3(10.0, 0.6, 7.2)
const DISTANCE: float = 12.5
const PITCH_DEGREES: float = 38.0
const SWAY_DEGREES: float = 11.0
const SWAY_SECONDS: float = 38.0

## The braziers, the statues flanking the doorway and the candles, in pixels, and how
## their fire burns.
const BRAZIERS: Array[Vector2] = [Vector2(112, 132), Vector2(528, 132)]
const STATUES: Array[Vector2] = [Vector2(212, 112), Vector2(428, 112)]
const CANDLES: Array[Vector2] = [Vector2(236, 286), Vector2(404, 286)]
const FIRE: Color = Color(1.0, 0.62, 0.32)
const CANDLE: Color = Color(1.0, 0.78, 0.52)

var _camera: Camera3D = null
var _lights: Array[OmniLight3D] = []
var _energies: Array[float] = []
var _time: float = 0.0


func _ready() -> void:
	# Nothing here is hidden by sight, so nothing is masked or cut away.
	RenderingServer.global_shader_parameter_set(VisionMask.ON_PARAMETER, 0.0)
	RenderingServer.global_shader_parameter_set(WorldView.CUTAWAY_PARAMETER, 0.0)
	add_child(WorldView.make_environment())

	var stone: Node3D = Node3D.new()
	stone.name = "Stone"
	add_child(stone)
	Architecture.build(FloorShape.new(WALLS, FLOORS, [], [], 32), stone)
	_dress(stone)
	_furnish()

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.fov = 42.0
	add_child(_camera)
	_camera.current = true
	_process(0.0)


func _process(delta: float) -> void:
	_time += delta
	var sway: float = deg_to_rad(SWAY_DEGREES) * sin(_time * TAU / SWAY_SECONDS)
	var pitch: float = deg_to_rad(PITCH_DEGREES)
	var back: Vector3 = Vector3(sin(sway) * cos(pitch), sin(pitch), cos(sway) * cos(pitch))
	_camera.global_position = FOCUS + back * DISTANCE
	_camera.look_at(FOCUS, Vector3.UP)
	for index in _lights.size():
		var flicker: float = (
			1.0
			+ sin(_time * 7.3 + float(index)) * 0.06
			+ sin(_time * 13.1 + float(index) * 2.0) * 0.04
		)
		_lights[index].light_energy = _energies[index] * flicker


func _furnish() -> void:
	var pitch: float = deg_to_rad(PITCH_DEGREES)
	var props: Texture2D = LitTexture.load_from(PropPainter.ATLAS)
	var fixtures: Texture2D = FixtureArt.texture()
	CardView.picture(
		self,
		props,
		Rect2(PropPainter.region_of(&"sarcophagus")),
		WorldSpace.to_view(Vector2(320, 262)),
		pitch,
		false,
		CardView.Masking.NONE
	)
	for at in STATUES:
		CardView.picture(
			self,
			props,
			Rect2(PropPainter.region_of(&"statue")),
			WorldSpace.to_view(at),
			pitch,
			false,
			CardView.Masking.NONE
		)
	for at in BRAZIERS:
		CardView.picture(
			self,
			fixtures,
			Rect2(FixturePainter.region_of(&"brazier")),
			WorldSpace.to_view(at),
			pitch,
			false,
			CardView.Masking.NONE
		)
		_fire(at, Vector2(56, 60), 56.0, 1.4, FIRE, 2.6, 9.0)
	for at in CANDLES:
		CardView.picture(
			self,
			props,
			Rect2(PropPainter.region_of(&"candelabra")),
			WorldSpace.to_view(at),
			pitch,
			false,
			CardView.Masking.NONE
		)
		for offset: Vector2 in [Vector2(-10, 0), Vector2(0, -6), Vector2(10, 0)]:
			_fire(
				at + Vector2(offset.x, 0.0), Vector2(14, 18), 59.0 - offset.y, 0.0, CANDLE, 0.0, 0.0
			)
		_add_light(WorldSpace.to_view(at, 1.8), CANDLE, 1.1, 5.0)


## A flame [param size] pixels across, burning [param lift] pixels up a picture standing at
## [param at], and a light with it when [param energy] is more than nought.
func _fire(
	at: Vector2,
	size: Vector2,
	lift: float,
	height: float,
	colour: Color,
	energy: float,
	reach: float
) -> void:
	var pitch: float = deg_to_rad(PITCH_DEGREES)
	var up: Vector3 = Vector3(0.0, cos(pitch), -sin(pitch))
	var feet: Vector3 = WorldSpace.to_view(at) + up * WorldSpace.metres(lift - size.y * 0.35)
	var flame: MeshInstance3D = CardView.picture(
		self, null, Rect2(Vector2.ZERO, size), feet, pitch, false, CardView.Masking.NONE, true
	)
	flame.set_instance_shader_parameter(&"anchor", Vector4(feet.x, 0.0, feet.z + 0.05, 0.0))
	if energy > 0.0:
		_add_light(WorldSpace.to_view(at, height), colour, energy, reach)


func _add_light(at: Vector3, colour: Color, energy: float, reach: float) -> void:
	var light: OmniLight3D = OmniLight3D.new()
	light.position = at
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = LightView.FALLOFF
	light.shadow_enabled = true
	add_child(light)
	_lights.append(light)
	_energies.append(energy)


## Blood on the flagstones and the bones of whoever it was.
func _dress(stone: Node3D) -> void:
	var dressing: FloorDressing = FloorDressing.new()
	var rng: DeterministicRng = DeterministicRng.new(20260929)
	for index in 14:
		var stain: FloorDressing.Stain = FloorDressing.Stain.new()
		stain.position = Vector2(rng.next_float(100.0, 540.0), rng.next_float(90.0, 360.0))
		stain.size = rng.next_float(1.0, 2.2)
		stain.angle = rng.next_float(0.0, TAU)
		stain.cell = rng.next_int(0, DecalPainter.SHAPES.size() - 1)
		var grime: bool = DecalPainter.SHAPES[stain.cell] == DecalPainter.Shape.GRIME
		stain.colour = FloorDressing.GRIME if grime else FloorDressing.BLOOD
		stain.wetness = 0.05 if grime else rng.next_float(0.5, 1.0)
		stain.strength = rng.next_float(0.7, 1.0)
		dressing.stains.append(stain)
	for spot: Array in [[Vector2(180, 350), &"bones"], [Vector2(470, 336), &"skull_pile"]]:
		var body: FloorDressing.Remains = FloorDressing.Remains.new()
		body.position = spot[0]
		body.kind = spot[1]
		dressing.remains.append(body)
	var laid: DressingView = DressingView.new()
	stone.add_child(laid)
	laid.build(dressing)
