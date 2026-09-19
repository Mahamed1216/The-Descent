class_name Corpse
extends LootSource
## What a creature leaves behind.
##
## A [LootSource] that is not searchable until its creature dies, and that names
## the body in its prompt. Rolling and scattering live in the base, so a corpse
## and an urn can never drift apart.
##
## Phase 6 makes carrying what comes out of here all the way to an extraction
## point the whole point of the run. Even now a searched body is information in
## its own right: the design bible has rival parties reading a floor by its
## corpses and the loot left behind them.
##
## Disabled until its creature dies, because a lootable body that exists before
## the kill would show up in interaction targeting mid fight.


## Makes the corpse searchable. Called when its creature dies.
func activate(creature_name: String) -> void:
	enabled = true
	prompt = "Search %s" % creature_name
