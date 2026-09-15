class_name Corpse
extends Interactable
## What a creature leaves behind.
##
## Empty in this phase. Phase 5 gives it a loot table and an inventory to pull
## from, and Phase 6 makes carrying that loot out the whole point of the run.
## What matters now is that a corpse exists, can be searched once, and is a
## piece of information in its own right: the design bible has rival parties
## reading a floor by the corpses and missing loot left behind.
##
## Disabled until its creature dies, because a lootable body that exists before
## the kill would show up in interaction targeting.

## Emitted the first time this corpse is searched.
signal looted(actor: Node)

var _searched: bool = false


## Whether this corpse has already been searched.
func is_searched() -> bool:
	return _searched


## Makes the corpse searchable. Called when its creature dies.
func activate(creature_name: String) -> void:
	enabled = true
	prompt = "Search %s" % creature_name


func can_interact(actor: Node) -> bool:
	return not _searched and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	_searched = true
	prompt = "Searched"
	# Nothing to take yet. Phase 5 rolls a loot table here.
	Log.info("Corpse", "%s searched and found nothing" % name)
	looted.emit(actor)
