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


## The point of this thing an actor standing at [param from] reaches for, in world
## space. Reach is measured to it.
##
## The node's own position for anything small. A door overrides it with the
## nearest point of its leaf, because a door is as wide as a passage and as deep as
## two walls: measured to its middle, the leaf's own collision held a player on the
## far side of a north or south door further away than they could reach, so those
## doors only ever opened from one side.
func interaction_point(_from: Vector2) -> Vector2:
	return global_position


## What pressing the button will do for [param actor], for the prompt on screen.
##
## A method rather than the field alone, because what a thing does can depend on
## who is asking and on what they carry: a locked door opens for the player
## holding its key and says it is locked to everybody else.
func get_prompt(_actor: Node) -> String:
	return prompt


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
