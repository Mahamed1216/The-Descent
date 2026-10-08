class_name RemoteRemains
extends Node2D
## What a fallen delver left, as a player sees it online (decision 0055): their body where it fell,
## drawn as the delver it was, lying dead; searched, what they carried at risk is laid round it.

## Whose they were.
var username: String = ""
var searched: bool = false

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


func pose() -> StringName:
	return &"death"


func get_facing_vector() -> Vector2:
	return Vector2.DOWN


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
