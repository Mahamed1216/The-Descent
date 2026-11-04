class_name SightFeed
extends Node
## What passes between an instance server and a player's machine, besides Netfox's movement
## (decision 0053).
##
## The same node stands at the same place on both, as RPCs need. The server tells each player,
## and that player alone, what their [SightLedger] says they can see; a player asks the server to
## do things, and the server decides. Nothing here lets a player's machine tell the server where
## anything is, and nothing the server sends was not first passed by that player's sight.
##
## Reliable for what must arrive, the ground, things appearing and leaving, doors and lamps
## changing; unordered loss allowed for where moving things are, which is said again next look.
##
## From milestone 11d (decision 0055) a player also asks to use what they were shown, to arrange,
## put down or drink from what they carry, and is told what they carry, how hurt they are, what
## the server decided that moves them, when their run is over, and when they go down a floor.

## On the server: a player asks to open or shut a door.
signal door_asked(peer: int, door_id: int)
## On the server: a player leaves on purpose, rather than being held as a dropped player is.
signal leave_asked(peer: int)
## On the server: a player asks to use the thing they were shown as [param thing_id]: search it,
## take it, go through it.
signal use_asked(peer: int, thing_id: int)
## On the server: a player asks for what they carry to be laid out as [param proposal] says.
signal arrange_asked(peer: int, proposal: Dictionary)
## On the server: a player asks to put [param item_id] down.
signal drop_asked(peer: int, item_id: String)
## On the server: a player asks to drink a draught: of [param kind], by item id, as a belt key
## asks (decision 0071), or the one the drink key would, for none.
signal drink_asked(peer: int, kind: String)
## On the server, started for tests only: a test player asks to be stood beside the nearest thing
## of [param kind] on their floor.
signal warp_asked(peer: int, kind: String)

## On a player's machine: the server says who they are and where they stand.
signal welcomed(facts: Dictionary)
## Ground first seen, as tile x, y pairs and their kinds.
signal ground_shown(tiles: PackedInt32Array, kinds: PackedByteArray)
## Things seen for the first time or again, in full.
signal things_appeared(entries: Array)
## Lasting things seen changed: a door opened, a lamp put out.
signal things_changed(entries: Array)
## Where the moving things in sight are now, as of a network tick.
signal things_moved(tick: int, entries: Array)
## Moving things no longer in sight.
signal things_vanished(ids: PackedInt32Array)
## Something for the player to read.
signal told(text: String)
## What the player carries, in full; see [method DelverPack.snapshot].
signal packed(snapshot: Dictionary)
## How hurt the player is.
signal vitals_shown(state: Dictionary)
## Something the server decided that moves the player's delver, against a network tick.
signal effect_taken(tick: int, kind: StringName, amount: float)
## The player's run is over, as [param outcome] says, and what it came to.
signal run_ended(outcome: String, summary: Dictionary)
## The player went down a floor: who and where they are now.
signal floor_changed(facts: Dictionary)


## Sends [param news] to [param peer] alone, each part by the channel it needs. [param tick] is
## the network tick it was seen at, so a late word about where something was is ignored.
func send(peer: int, news: SightLedger.News, tick: int) -> void:
	if not news.tiles.is_empty():
		show_ground.rpc_id(peer, news.tiles, news.kinds)
	if not news.appeared.is_empty():
		show_things.rpc_id(peer, news.appeared)
	var lasting: Array[Dictionary] = []
	var passing: Array[Dictionary] = []
	for entry in news.changed:
		# Where a moving thing is, said again every look while it is seen, may be lost on the
		# way; a door opening, or a creature falling, may not.
		if entry.get("lasting", true):
			lasting.append(entry)
		else:
			passing.append(entry)
	if not lasting.is_empty():
		change_things.rpc_id(peer, lasting)
	if not passing.is_empty():
		move_things.rpc_id(peer, tick, passing)
	if not news.vanished.is_empty():
		hide_things.rpc_id(peer, news.vanished)


## A player asks to open or shut the door they were shown as [param door_id].
@rpc("any_peer", "call_remote", "reliable")
func ask_door(door_id: int) -> void:
	if multiplayer.is_server():
		door_asked.emit(multiplayer.get_remote_sender_id(), door_id)


## A player leaves the instance on purpose: gone at once, as abandoning is, rather than held.
@rpc("any_peer", "call_remote", "reliable")
func leave() -> void:
	if multiplayer.is_server():
		leave_asked.emit(multiplayer.get_remote_sender_id())


## A player asks to use the thing they were shown as [param thing_id].
@rpc("any_peer", "call_remote", "reliable")
func ask_use(thing_id: int) -> void:
	if multiplayer.is_server():
		use_asked.emit(multiplayer.get_remote_sender_id(), thing_id)


## A player asks for what they carry to be laid out as [param proposal] says.
@rpc("any_peer", "call_remote", "reliable")
func arrange(proposal: Dictionary) -> void:
	if multiplayer.is_server():
		arrange_asked.emit(multiplayer.get_remote_sender_id(), proposal)


## A player asks to put [param item_id] down at their feet.
@rpc("any_peer", "call_remote", "reliable")
func drop(item_id: String) -> void:
	if multiplayer.is_server():
		drop_asked.emit(multiplayer.get_remote_sender_id(), item_id)


## A player asks to drink a draught from their bag: of [param kind], by item id, as a belt key
## does, a healing draught or a mana draught; or, for none, the one the drink key would.
@rpc("any_peer", "call_remote", "reliable")
func drink(kind: String) -> void:
	if multiplayer.is_server():
		drink_asked.emit(multiplayer.get_remote_sender_id(), kind.left(40))


## A test player asks to be stood beside the nearest thing of [param kind]. Heard only by an
## instance server started with its test hooks, which no instance a player can reach ever is.
@rpc("any_peer", "call_remote", "reliable")
func warp(kind: String) -> void:
	if multiplayer.is_server():
		warp_asked.emit(multiplayer.get_remote_sender_id(), kind)


@rpc("authority", "call_remote", "reliable")
func welcome(facts: Dictionary) -> void:
	welcomed.emit(facts)


@rpc("authority", "call_remote", "reliable")
func show_ground(tiles: PackedInt32Array, kinds: PackedByteArray) -> void:
	ground_shown.emit(tiles, kinds)


@rpc("authority", "call_remote", "reliable")
func show_things(entries: Array) -> void:
	things_appeared.emit(entries)


@rpc("authority", "call_remote", "reliable")
func change_things(entries: Array) -> void:
	things_changed.emit(entries)


@rpc("authority", "call_remote", "unreliable_ordered")
func move_things(tick: int, entries: Array) -> void:
	things_moved.emit(tick, entries)


@rpc("authority", "call_remote", "reliable")
func hide_things(ids: PackedInt32Array) -> void:
	things_vanished.emit(ids)


@rpc("authority", "call_remote", "reliable")
func tell(text: String) -> void:
	told.emit(text)


@rpc("authority", "call_remote", "reliable")
func pack(snapshot: Dictionary) -> void:
	packed.emit(snapshot)


@rpc("authority", "call_remote", "reliable")
func vitals(state: Dictionary) -> void:
	vitals_shown.emit(state)


@rpc("authority", "call_remote", "reliable")
func effect(tick: int, kind: StringName, amount: float) -> void:
	effect_taken.emit(tick, kind, amount)


@rpc("authority", "call_remote", "reliable")
func end_run(outcome: String, summary: Dictionary) -> void:
	run_ended.emit(outcome, summary)


@rpc("authority", "call_remote", "reliable")
func change_floor(facts: Dictionary) -> void:
	floor_changed.emit(facts)
