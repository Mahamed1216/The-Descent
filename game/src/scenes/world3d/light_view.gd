class_name LightView
extends OmniLight3D
## A light of the 3D picture, burning wherever a light of the game burns.
##
## Everything about it is read from its [Torch] every frame: where it is, whether it
## burns, its colour, how it flickers, and how far it reaches. It is never allowed to
## reach further than the game's own light does. That is what keeps the 3D picture from
## lighting stone the game treats as dark: a light's range here is its radius there, and
## beyond its range an omni light adds nothing at all.
##
## It casts shadows, so it stops at walls and shut doors as the game's light does.

## How high above the floor each kind of fire burns, in metres. Candles burn as high as
## their flames are painted. A brazier's light stands in the middle of its fire, which rises
## a pace above the coals in its bowl; any lower and the bowl's rim, a hand under the light,
## glares white.
const BRAZIER_HEIGHT: float = 1.55
const SCONCE_HEIGHT: float = 2.1
const HAND_HEIGHT: float = 1.3
const PLANTED_HEIGHT: float = 0.95

## Engine brightness for a torch of energy one.
const ENERGY_SCALE: float = 2.4

## How quickly the light fades with distance inside its range. Zero keeps it level until
## the edge, where the engine's own window takes it to nothing; higher gives the tight
## bright centre the art direction asks for.
const FALLOFF: float = 0.55

## How high the ground is under a point of the plane, in metres, so a torch carried down
## the stairs goes down them. Level ground when nothing says otherwise.
var ground: Callable = func(_point: Vector2) -> float: return 0.0

var _torch: Torch = null


## Burns for [param torch] from now on.
func watch(torch: Torch) -> void:
	_torch = torch
	name = "Light%d" % torch.get_instance_id()
	omni_attenuation = FALLOFF
	omni_shadow_mode = OmniLight3D.SHADOW_CUBE
	shadow_enabled = true
	shadow_bias = 0.04
	shadow_normal_bias = 1.2
	light_specular = 0.6
	sync()


## The torch this light burns for.
func get_torch() -> Torch:
	return _torch


func _process(_delta: float) -> void:
	sync()


## Takes on everything the torch is doing now.
func sync() -> void:
	if _torch == null or not is_instance_valid(_torch) or not _torch.is_inside_tree():
		visible = false
		return
	visible = _torch.lit
	var at: Vector2 = _torch.global_position
	var standing: Vector2 = burns_over(_torch)
	global_position = WorldSpace.to_view(standing, height_of(_torch) + float(ground.call(at)))
	# Moved off the game's own light, it reaches that much less far, so it still lights
	# nothing the game's light does not.
	omni_range = maxf(0.0, WorldSpace.metres(_torch.radius - standing.distance_to(at)))
	light_color = _torch.colour
	light_energy = ENERGY_SCALE * _torch.energy * _torch.get_brightness()


## Where on the plane the fire of [param torch] burns over, in pixels.
##
## The torch's own place for everything but candles. The 2D world stands a candle's light
## part way up the picture of its candles, which on the plane is a pace north of them, so
## in the 3D picture it would burn behind the candelabrum rather than on it. It burns over
## the candles instead.
static func burns_over(torch: Torch) -> Vector2:
	var candles: LightableProp = torch.get_parent() as LightableProp
	if candles != null:
		return candles.global_position
	return torch.global_position


## How high the fire of [param torch] burns: in a brazier, on a wall, in a hand, on a
## candle, or planted on the floor where it was put down.
static func height_of(torch: Torch) -> float:
	if torch is WallSconce:
		return SCONCE_HEIGHT
	if torch.fixture != &"":
		return BRAZIER_HEIGHT
	if torch.get_parent() is Player:
		return HAND_HEIGHT
	var candles: LightableProp = torch.get_parent() as LightableProp
	if candles != null and candles.definition != null:
		return WorldSpace.metres(candles.definition.flame_height())
	return PLANTED_HEIGHT
