class_name DungeonKey
extends Interactable
## A key lying on the floor, opening one locked door on this floor.
##
## Carries a [Concealable] like anything else worth knowing about: a key in an
## unlit room has to be found, not spotted across a black screen.
##
## Keys are run scoped. [RunState] drops them when the run ends, so a key can
## never be carried out through extraction and reused.

## Which lock this opens. Must match the door's key id.
@export var key_id: StringName = &"catacomb_key"

var _taken: bool = false

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func can_interact(actor: Node) -> bool:
	return not _taken and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	_taken = true
	RunState.grant_key(key_id)
	if actor != null and actor.has_method("tell"):
		actor.call("tell", "Took a key for a locked door.")
	# Removed rather than hidden: a taken key is gone from the world, and
	# leaving it in the tree would keep it in the interaction search.
	queue_free()


func _on_visual_draw() -> void:
	FixtureArt.draw(_visual, &"key")
