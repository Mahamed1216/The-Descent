class_name Interactable
extends Area2D
## Base for anything the player can reach out and use.
##
## Doors, containers, levers, torch sconces and extraction points all derive
## from this. The player finds candidates by overlap and picks one with
## [InteractionSelector], so nothing here needs to know about the player.
##
## [member enabled] exists because availability is a gameplay state, not a
## question of whether the node is present: a locked door is still there, and
## an extraction point that has not opened yet must still occupy its space.

## Emitted after a successful interaction.
signal interacted(actor: Node)

## Short verb shown in the interaction prompt.
@export var prompt: String = "Use"

## When false the object is visible and solid but cannot be used.
@export var enabled: bool = true


## Whether [param actor] may use this right now. Subclasses narrow this for
## locks, key requirements and one-use objects.
func can_interact(_actor: Node) -> bool:
	return enabled


## Uses the object. Refused silently when [method can_interact] says no.
func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	_on_interact(actor)
	interacted.emit(actor)
	return true


## Subclass hook, called before [signal interacted] is emitted.
func _on_interact(_actor: Node) -> void:
	pass
