class_name RemoteRemains
extends Node2D
## What a fallen delver left, as a player sees it online (decision 0055): their body where it fell,
## drawn as the delver it was, lying dead; searched, what they carried at risk is laid round it.
##
## It lies the way the delver fell, and as far through falling as the delver had got: the server
## lays it a moment after the fall began, in place of the falling delver, so the fall goes on rather
## than starting again from its feet; and a body that comes into sight long after lies still.

## Whose they were.
var username: String = ""
var searched: bool = false
## Which way they faced as they fell, and the network tick their fall began on: -1 when the server
## did not say, a body down long ago.
var facing: Facing.Direction = Facing.Direction.SOUTH
var fell_tick: int = -1

## What it holds, for the 3D view, which draws it as any delver.
var light_item: LightItem = null
var weapon: ItemDefinition = null
var shield: ItemDefinition = null
var held_dyes: Dictionary = {}
var climb_height: float = 0.0
var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)
var velocity: Vector2 = Vector2.ZERO


func _ready() -> void:
	var look: DelverLook = DelverLook.new()
	look.name = "Look"
	add_child(look)


## Takes what the server says of it.
func take(said: Dictionary) -> void:
	username = str(said.get("name", username)).left(32)
	searched = bool(said.get("searched", searched))
	facing = clampi(int(said.get("f", facing)), 0, Facing.Direction.size() - 1) as Facing.Direction
	fell_tick = int(said.get("fell", fell_tick))


func pose() -> StringName:
	return &"death"


## How long ago it began to fall, in seconds: how far into its fall it is drawn from.
func fallen_for() -> float:
	if fell_tick < 0:
		return INF
	return maxf(0.0, NetworkTime.ticks_to_seconds(NetworkTime.tick - fell_tick))


func get_facing_vector() -> Vector2:
	return Facing.to_vector(facing)


func is_carrying_torch() -> bool:
	return false


func is_guarding() -> bool:
	return false


## What pressing the interact key over it would do, for the prompt.
func get_prompt(_actor: Node) -> String:
	if searched:
		return ""
	return (
		"Search the remains of %s" % username if not username.is_empty() else "Search the remains"
	)
