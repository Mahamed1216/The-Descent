class_name Rift
extends Area2D
## A tear in the Void: step into it and step out of its twin, somewhere else on the floor.
##
## Rifts come in pairs, paired across the whole floor when it is built, so where one leads is
## not where it looks as if it should: the Void's own geometry, reality bending under a
## delver's feet. A rift gives off its own cold light, so it is a landmark in the dark, and
## the room at the far end of it is seen the moment it is stepped into, lit or not by
## whatever is there.

## How long a rift rests after it is used, from either end, in seconds: long enough to step
## off it rather than straight back.
const REST: float = 1.5

## How far its light reaches, in pixels, and its colour.
const LIGHT_REACH: float = 100.0
const LIGHT: Color = Color(0.7, 0.45, 1.0)

## Where it leads.
var twin: Rift = null

var _rest_until: float = 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()
	FireLight.kindle(self, LIGHT_REACH, LIGHT)


## Joins [param a] and [param b], each leading to the other.
static func join(a: Rift, b: Rift) -> void:
	a.twin = b
	b.twin = a


## Whether stepping in now would carry anyone anywhere.
func is_open() -> bool:
	return twin != null and is_instance_valid(twin) and _now() >= _rest_until


## Carries [param body] to the twin, if it is open.
func carry(body: Node2D) -> bool:
	if not is_open():
		return false
	_rest_until = _now() + REST
	twin._rest_until = _now() + REST
	body.global_position = twin.global_position
	if body.has_method(&"tell"):
		body.call(&"tell", "The rift takes you somewhere else.")
	NoiseBus.announce(self, twin.global_position, 320.0, &"rift")
	return true


## How it is drawn: a tear of violet light in the floor.
func drawn_fixtures() -> Array[StringName]:
	return [&"rift"]


func _on_body_entered(body: Node2D) -> void:
	var player: Player = body as Player
	if player == null or player.crossing.is_active():
		return
	carry(player)


func _on_visual_draw() -> void:
	FixtureArt.draw(_visual, &"rift")


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
