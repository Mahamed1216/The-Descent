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

## On the server: a player asks to open or shut a door.
signal door_asked(peer: int, door_id: int)
## On the server: a player leaves on purpose, rather than being held as a dropped player is.
signal leave_asked(peer: int)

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
		if entry["kind"] == SightLedger.DELVER or entry["kind"] == SightLedger.GLOW:
			passing.append(entry)
		else:
			lasting.append(entry)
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
