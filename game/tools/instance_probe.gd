extends Node2D
## A scripted player for testing an instance server (decisions 0053 and 0055): it joins with a
## ticket, follows a list of steps instead of a keyboard ([ScriptedPlayer]), and prints everything
## the server tells it, one JSON line each, for a runner to judge.
##
##   Godot --headless --path game res://tools/instance_probe.tscn -- \
##       --join=127.0.0.1:17777 --ticket=<ticket> --steps=<steps>
##
## The ticket may come from DESCENT_TICKET instead of the command line, and the steps from a file,
## with [code]--steps-file=<path>[/code], when there are too many for one. Besides the scripted
## player's own steps, a probe knows:
## - door: asks for the nearest door it was shown, wherever it is, so the server's answer can be
##   judged too;
## - use:<kind>: asks to use the nearest thing of that kind it was shown (item, container, gold,
##   remains, body, key, exit, stairs);
## - seek:<kind>:<seconds>: steers straight at the nearest thing of that kind it was shown, or at
##   the nearest other delver for "delver", for so long;
## - warp:<kind>: asks a server started with its test hooks to stand it beside the nearest such
##   thing, as if it had walked there; warp:player:<name>, beside that player; warp:wound:<health>,
##   left with that much health, so one blow ends it;
## - drink, drop: drinks a draught, or puts down the first thing in its bag;
## - invite, or invite:<name>: invites the nearest other player it was shown, or the one called
##   that, to its party; accept, decline: answers the last invitation (decision 0056);
## - say:<words>: says the words, with underscores for spaces, to the party if they begin "/p"
##   (decision 0057);
## - mute, unmute, block, report: about the nearest other player it was shown; mute:line and
##   report:line, about whoever said the last line it heard unseen;
## - voice:<seconds>: speaks aloud for so long, a tone squeezed with Opus as a microphone's voice
##   would be (decision 0058); flood: sends a hundred and fifty frames at once; junk: sends twenty
##   packets no encoder would make;
## - spam:<count>: asks to use that many things at once, as a machine flooding the server would
##   (decision 0059).
##
## What it hears aloud it notes as each voice begins, and counts, and says at the end.

const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"
## How often the probe says where its own delver is, in seconds.
const POSITION_EVERY: float = 0.5
## The longest a probe runs, whatever its steps say, unless asked for longer with
## [code]--limit=<seconds>[/code], as a soak's players are; and the longest it may be asked for.
const LIMIT_SECONDS: float = 120.0
const MOST_SECONDS: float = 14400.0

var _steps: PackedStringArray = PackedStringArray()
var _limit: float = LIMIT_SECONDS
## Words any of which, heard said, ends an await step: for players filmed together.
var _release_on: PackedStringArray = PackedStringArray()
var _clock: float = 0.0
var _since_position: float = 0.0
var _delver: NetDelver = null
## Where each thing it was shown lies, by id, and what kind it is; and the last state of each.
var _where: Dictionary = {}
var _kinds: Dictionary = {}
var _states: Dictionary = {}
var _tiles: int = 0
## What it carries, as last told.
var _pack: Dictionary = {}
## The last invitation's number.
var _invitation: int = 0
## The number of the last line it heard from somebody it could not see.
var _unseen_line: int = 0
## Every voice heard, by the stream it came as: {"how", "count", "first", "most_bytes"}.
var _voices: Dictionary = {}
## Its own voice: a tone through the game's own encoder.
var _mic: VoiceMic = null
var _tone: ToneSource = null

@onready var _feed: SightFeed = $Feed
@onready var _talk: TalkFeed = $Talk
@onready var _voice: VoiceFeed = $Voice
@onready var _link: InstanceLink = $Link
@onready var _delvers: Node2D = $World/Delvers
@onready var _player: ScriptedPlayer = $Player


func _ready() -> void:
	var address: String = ""
	var ticket: String = OS.get_environment("DESCENT_TICKET")
	for argument in OS.get_cmdline_user_args():
		var value: String = argument.substr(argument.find("=") + 1)
		if argument.begins_with("--join="):
			address = value
		elif argument.begins_with("--ticket="):
			ticket = value
		elif argument.begins_with("--steps="):
			_steps = value.split(",", false)
		elif argument.begins_with("--steps-file="):
			# Steps too many for a command line, as an hour's walking is.
			_steps = FileAccess.get_file_as_string(value).strip_edges().split(",", false)
		elif argument.begins_with("--limit="):
			_limit = clampf(value.to_float(), 1.0, MOST_SECONDS)
		elif argument.begins_with("--release-on="):
			_release_on = value.split("|", false)
	var where: Dictionary = InstanceLink.parse_address(address)
	if int(where["port"]) == 0 or ticket.is_empty():
		_say("refused", {"reason": "no --join or ticket"})
		get_tree().quit(2)
		return
	_link.joined.connect(func(peer: int) -> void: _say("joined", {"peer": peer}))
	_link.refused.connect(_on_refused)
	_link.lost.connect(func() -> void: _finish("lost"))
	_feed.welcomed.connect(_on_welcomed)
	_feed.floor_changed.connect(_on_floor_changed)
	_feed.ground_shown.connect(_on_ground)
	_feed.things_appeared.connect(_on_appeared)
	_feed.things_changed.connect(_on_changed)
	_feed.things_moved.connect(_on_moved)
	_feed.things_vanished.connect(_on_vanished)
	_feed.told.connect(func(text: String) -> void: _say("told", {"text": text}))
	_feed.packed.connect(_on_packed)
	_feed.vitals_shown.connect(_on_vitals)
	_feed.effect_taken.connect(_on_effect)
	_feed.run_ended.connect(_on_run_ended)
	_talk.invited.connect(_on_invited)
	_talk.party_shown.connect(_on_party)
	_talk.heard.connect(_on_heard)
	_voice.relayed.connect(_on_voice)
	# Its voice's encoder made at once, as a player's machine makes it when the floor opens.
	_mic = VoiceMic.new()
	_mic.name = "Mic"
	_mic.input_rate = VoiceMic.OPUS_RATE
	add_child(_mic)
	_mic.frame_ready.connect(
		func(frame: int, packet: PackedByteArray) -> void:
			_voice.speak.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, frame, packet)
	)
	_talk.words_given.connect(
		func(strong: Array, whole: Array) -> void:
			_say("words", {"strong": strong.size(), "whole": whole.size()})
	)
	_player.stepped.connect(_on_step)
	_player.door_wanted.connect(_ask_nearest.bind("door"))
	_player.leave_wanted.connect(_leave)
	_player.aim_at = _nearest_of
	_player.finished.connect(func() -> void: _finish("done"))
	_player.drink_wanted.connect(
		func(kind: String) -> void:
			_say("drinking", {"kind": kind})
			_feed.drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, kind)
	)
	var error: int = _link.join(str(where["host"]), int(where["port"]), ticket)
	if error != OK:
		_on_refused(error_string(error))


func _process(delta: float) -> void:
	_clock += delta
	if _clock > _limit:
		_finish("limit")
		return
	if _delver == null or not is_instance_valid(_delver):
		return
	_since_position += delta
	if _since_position >= POSITION_EVERY:
		_since_position = 0.0
		# Where it stands, and its mana as its own machine predicts it (decision 0071).
		_say(
			"position",
			{
				"x": _delver.global_position.x,
				"y": _delver.global_position.y,
				"mana": snappedf(_delver.mana.get_current(), 0.1),
			}
		)


## The steps the scripted player does not know itself, read as it reaches them.
func _on_step(step: String) -> void:
	_say("step", {"step": step})
	var parts: PackedStringArray = step.split(":")
	match parts[0]:
		"use":
			_ask_nearest(parts[1] if parts.size() > 1 else "")
		"warp":
			# Everything after the step's name: a kind, or player:<name>.
			_feed.warp.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, step.substr(5))
		"drink":
			_feed.drink.rpc_id(
				MultiplayerPeer.TARGET_PEER_SERVER, parts[1] if parts.size() > 1 else ""
			)
		"wear":
			_wear(parts[1] if parts.size() > 1 else "shield")
		"invite":
			var asked: int = _id_named(parts[1]) if parts.size() > 1 else _nearest_id_of("delver")
			_say("inviting", {"id": asked})
			if asked != -1:
				_talk.invite.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, asked)
		"accept", "decline":
			_talk.answer_invite.rpc_id(
				MultiplayerPeer.TARGET_PEER_SERVER, _invitation, parts[0] == "accept"
			)
		"say":
			var text: String = step.substr(4).replace("_", " ")
			_talk.say.rpc_id(
				MultiplayerPeer.TARGET_PEER_SERVER,
				text.trim_prefix("/p").strip_edges(),
				text.begins_with("/p")
			)
		"mute", "unmute", "block", "report":
			_act(parts[0], parts.size() > 1 and parts[1] == "line")
		"voice":
			_speak_aloud(float(parts[1]) if parts.size() > 1 else 1.0)
		"flood":
			# One well-formed frame, a hundred and fifty times at once: the server passes sixty at most,
			# and the rest stop short of what it lets a machine go for (decision 0059).
			var frame: PackedByteArray = PackedByteArray([0x08])
			frame.resize(40)
			for index in 150:
				_voice.speak.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, index, frame)
		"spam":
			for index in int(parts[1]) if parts.size() > 1 else 500:
				_feed.ask_use.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, 1_000_000 + index)
		"junk":
			# Stereo, three frames: nothing the game's encoder makes, and never passed on.
			var junk: PackedByteArray = PackedByteArray()
			junk.resize(300)
			junk.fill(0xFF)
			for index in 20:
				_voice.speak.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, index, junk)
		"drop":
			var bag: Array = _pack.get("bag", [])
			if not bag.is_empty():
				_feed.drop.rpc_id(
					MultiplayerPeer.TARGET_PEER_SERVER, str((bag[0] as Dictionary)["id"])
				)


## Takes a light out of the off hand where a shield is packed for it, into the shield's own cells:
## a first kit goes on by itself at the door with its torch in hand (decision 0076).
func _free_hand_for_shield(worn: Array, cells: Array, taken: Dictionary, bases: Dictionary) -> void:
	for cell: Variant in cells:
		if not bases.get(str((cell as Dictionary).get("id", ""))) is ShieldItem:
			continue
		for row: Variant in worn:
			var held: Dictionary = row as Dictionary
			if bases.get(str(held.get("id", ""))) is LightItem:
				worn.erase(row)
				taken.erase(int(held["slot"]))
				var at: Dictionary = (cell as Dictionary).duplicate()
				at["id"] = held["id"]
				cells.append(at)
				return


## Wears what it carries that can be worn, each in its slot while the slot is free, as a player
## opening the pack would: a shield before a torch in the off hand, unless [param prefer] is
## "torch". Asks the server to take the arrangement, as the pack shutting does (decision 0055).
func _wear(prefer: String) -> void:
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var bases: Dictionary = {}
	for entry: Variant in _pack.get("items", []):
		var item: Dictionary = entry as Dictionary
		bases[str(item.get("item_id", ""))] = catalogue.find_definition(
			StringName(str(item.get("definition", "")))
		)
	var worn: Array = (_pack.get("worn", []) as Array).duplicate(true)
	var taken: Dictionary = {}
	for row: Variant in worn:
		taken[int((row as Dictionary).get("slot", -1))] = true
	var cells: Array = (_pack.get("bag", []) as Array).duplicate(true)
	if prefer != "torch":
		_free_hand_for_shield(worn, cells, taken, bases)
	var first: Callable = func(cell: Variant) -> int:
		var base: ItemDefinition = bases.get(str((cell as Dictionary).get("id", "")))
		var wanted: bool = base is ShieldItem if prefer != "torch" else base is LightItem
		return 0 if wanted else 1
	cells.sort_custom(func(a: Variant, b: Variant) -> bool: return first.call(a) < first.call(b))
	var bag: Array = []
	for cell: Variant in cells:
		var base: ItemDefinition = bases.get(str((cell as Dictionary).get("id", "")))
		if base != null and base.is_wearable() and not taken.has(base.slot):
			worn.append({"id": str((cell as Dictionary)["id"]), "slot": base.slot})
			taken[base.slot] = true
		else:
			bag.append(cell)
	_say("wearing", {"worn": worn.size(), "bag": bag.size()})
	_feed.arrange.rpc_id(
		MultiplayerPeer.TARGET_PEER_SERVER, {"bag": bag, "box": _pack.get("box", []), "worn": worn}
	)


## Asks the server to [param action] the nearest other player it was shown, or whoever said the
## last line it heard unseen.
func _act(action: String, by_line: bool) -> void:
	var thing: int = -1 if by_line else _nearest_id_of("delver")
	var line: int = _unseen_line if by_line else 0
	_say("acting", {"action": action, "id": thing, "line": line})
	_talk.act.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, action, maxi(thing, 0), line)


func _on_heard(line: Dictionary) -> void:
	if not line.has("name"):
		_unseen_line = int(line.get("id", 0))
	_say("heard", line)
	# A line it was told to wait for ends an await step (--release-on=<word>|<word>).
	for word in _release_on:
		if str(line.get("text", "")).containsn(word):
			_player.release()
			break


## A tone at the rate the microphone would give it, as time passes and no faster.
class ToneSource:
	extends RefCounted

	var _began: int = Time.get_ticks_usec()
	var _given: int = 0

	func take(needed: int) -> PackedVector2Array:
		var owed: int = int(float(Time.get_ticks_usec() - _began) * 0.048) - _given
		if owed < needed:
			return PackedVector2Array()
		var chunk: PackedVector2Array = PackedVector2Array()
		chunk.resize(needed)
		for index in needed:
			var sample: float = 0.3 * sin(TAU * 220.0 * float(_given + index) / 48000.0)
			chunk[index] = Vector2(sample, sample)
		_given += needed
		return chunk


## Speaks aloud for [param seconds]: a tone through the game's own encoder, sent as a player's
## machine sends its microphone's.
func _speak_aloud(seconds: float) -> void:
	_tone = ToneSource.new()
	_mic.source = _tone.take
	_say("speaking", {"seconds": seconds, "began": _mic.start()})
	await get_tree().create_timer(seconds).timeout
	_mic.stop()


func _on_voice(stream: int, how: int, frame: int, packet: PackedByteArray) -> void:
	if not _voices.has(stream):
		_voices[stream] = {"how": how, "count": 0, "first": frame, "most_bytes": 0}
		_say("voice_began", {"stream": stream, "how": how, "frame": frame})
	var voice: Dictionary = _voices[stream]
	voice["count"] = int(voice["count"]) + 1
	voice["most_bytes"] = maxi(int(voice["most_bytes"]), packet.size())


## Leaves on purpose: the server lets the delver go at once rather than holding it.
func _leave() -> void:
	_say("leaving", {})
	_feed.leave.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
	await get_tree().create_timer(0.3).timeout
	_finish("left")


## Asks to use the nearest thing of [param kind] it was shown.
func _ask_nearest(kind: String) -> void:
	var best: int = -1
	var best_distance: float = INF
	for id: int in _where.keys():
		if not _is_kind(id, kind):
			continue
		var distance: float = (_where[id] as Vector2).distance_to(_delver.global_position)
		if distance < best_distance:
			best = id
			best_distance = distance
	_say("asked", {"kind": kind, "id": best, "distance": best_distance})
	if best == -1:
		return
	if kind == "door":
		_feed.ask_door.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, best)
	else:
		_feed.ask_use.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, best)


## Whether [param id] is a thing of [param kind]: a body is a dead creature.
func _is_kind(id: int, kind: String) -> bool:
	var named: String = str(_kinds.get(id, ""))
	var state: Dictionary = _states.get(id, {})
	if kind == "body":
		return named == "creature" and bool(state.get("dead", false))
	if kind == "creature":
		return named == "creature" and not bool(state.get("dead", false))
	return named == kind


func _on_invited(invitation: Dictionary) -> void:
	_invitation = int(invitation.get("number", 0))
	_say(
		"invited",
		{
			"name": invitation.get("name", ""),
			"rs": invitation.get("rs", 0),
			"ps": invitation.get("ps", 0),
		}
	)


func _on_party(members: Array) -> void:
	var shown: Array = []
	for member: Variant in members:
		var row: Dictionary = member if member is Dictionary else {}
		shown.append({"name": row.get("name", ""), "state": row.get("state", "")})
	_say("party", {"members": shown})


## The id of the player called [param name] it was shown, or -1.
func _id_named(name: String) -> int:
	for id: int in _states.keys():
		if _is_kind(id, "delver") and str((_states[id] as Dictionary).get("name", "")) == name:
			return id
	return -1


## The id of the nearest thing of [param kind] shown, or -1.
func _nearest_id_of(kind: String) -> int:
	var best: int = -1
	var best_distance: float = INF
	for id: int in _where.keys():
		if not _is_kind(id, kind):
			continue
		var distance: float = (_where[id] as Vector2).distance_to(_delver.global_position)
		if distance < best_distance:
			best = id
			best_distance = distance
	return best


func _nearest_of(kind: String) -> Vector2:
	var best: Vector2 = Vector2.INF
	if _delver == null or not is_instance_valid(_delver):
		return best
	for id: int in _where.keys():
		if not _is_kind(id, kind):
			continue
		var at: Vector2 = _where[id]
		if (
			best == Vector2.INF
			or at.distance_to(_delver.global_position) < best.distance_to(_delver.global_position)
		):
			best = at
	return best


func _on_welcomed(facts: Dictionary) -> void:
	_say("welcome", {"facts": facts.keys(), "name": facts.get("name", "")})
	_stand(facts)
	# Once Netfox's clock agrees with the server's, the steps begin.
	if not NetworkTime.is_initial_sync_done():
		await NetworkTime.after_sync
	_say("synced", {})
	_player.play(_delver, _steps)


## Stood elsewhere: down the stairs, or moved by a test hook. What it was shown is forgotten.
func _on_floor_changed(facts: Dictionary) -> void:
	_say(
		"floor",
		{"floor": facts.get("floor", 0), "x": facts.get("x", 0.0), "y": facts.get("y", 0.0)}
	)
	_where.clear()
	_kinds.clear()
	_states.clear()
	var scripted: bool = _delver != null
	if _delver != null:
		_delvers.remove_child(_delver)
		_delver.queue_free()
	_stand(facts)
	if scripted:
		_player.retarget(_delver)


func _stand(facts: Dictionary) -> void:
	var peer: int = int(facts.get("peer", 0))
	_delver = (load(DELVER_SCENE) as PackedScene).instantiate()
	_delver.name = str(peer)
	_delver.peer_id = peer
	_delver.position = Vector2(float(facts.get("x", 0.0)), float(facts.get("y", 0.0)))
	# Its class's numbers, as the game's own delver is given them, before it is in the tree so its
	# health and stamina are made at the class's size (decision 0069).
	var definition: ClassDefinition = ClassRoster.shipped().find(
		StringName(str(facts.get("class", "")))
	)
	ClassEffects.apply_to_net_delver(_delver, definition)
	_delvers.add_child(_delver)
	_dress()


## Dresses its own delver in what the server last said it wears, as the game's does, so what it
## predicts and what its fights choose follow the weapon in hand.
func _dress() -> void:
	if _delver == null or not is_instance_valid(_delver) or _pack.is_empty():
		return
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var by_id: Dictionary = {}
	for row: Variant in _pack.get("items", []):
		var item: ItemInstance = ItemInstance.from_dictionary(row as Dictionary, catalogue)
		if item != null:
			by_id[item.item_id] = item
	var worn: Loadout = Loadout.new()
	for row: Variant in _pack.get("worn", []):
		var item: ItemInstance = by_id.get(str((row as Dictionary).get("id", "")), null)
		if item != null:
			worn.equip(int((row as Dictionary).get("slot", -1)), item)
	_delver.equip(LoadoutEffects.of(worn, 0.0))


func _on_ground(_tiles_shown: PackedInt32Array, kinds: PackedByteArray) -> void:
	_tiles += kinds.size()
	_say("ground", {"count": kinds.size(), "total": _tiles})


func _on_appeared(entries: Array) -> void:
	_note(entries)
	_say("appeared", {"things": _summary(entries)})


func _on_changed(entries: Array) -> void:
	_note(entries)
	_say("changed", {"things": _summary(entries)})


func _on_moved(tick: int, entries: Array) -> void:
	_note(entries)
	_say("moved", {"tick": tick, "things": _summary(entries)})


func _on_vanished(ids: PackedInt32Array) -> void:
	for id in ids:
		_where.erase(id)
		_kinds.erase(id)
		_states.erase(id)
	_say("vanished", {"ids": Array(ids)})


func _on_packed(snapshot: Dictionary) -> void:
	_pack = snapshot
	var worn: Array = []
	for slot: Variant in snapshot.get("worn", []):
		worn.append(str((slot as Dictionary).get("id", "")))
	# The arrows it carries, counted out of every bundle (decision 0070).
	var arrows: int = 0
	for entry: Variant in snapshot.get("items", []):
		var item: Dictionary = entry as Dictionary
		if str(item.get("definition", "")) == "arrows":
			arrows += maxi(0, int(item.get("charges_remaining", 0)))
	_say(
		"pack",
		{
			"items": (snapshot.get("items", []) as Array).size(),
			"bag": (snapshot.get("bag", []) as Array).size(),
			"worn": worn.size(),
			"gold": snapshot.get("gold", 0),
			"arrows": arrows,
		}
	)
	_dress()


## Its health as the server tells it, passed to the scripted player's fights.
func _on_vitals(state: Dictionary) -> void:
	_say("vitals", state)
	var most: float = float(state.get("max", 0.0))
	if most > 0.0:
		_player.fighter.health_ratio = float(state.get("hp", most)) / most


func _on_effect(tick: int, kind: StringName, amount: float) -> void:
	_say("effect", {"tick": tick, "kind": String(kind), "amount": amount})
	if _delver != null:
		_delver.take_effect(tick, kind, amount)


func _on_run_ended(outcome: String, summary: Dictionary) -> void:
	_say("ended", {"outcome": outcome, "summary": summary.keys(), "told": summary.get("told", "")})


func _note(entries: Array) -> void:
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		var id: int = int((entry as Dictionary).get("id", 0))
		var state: Dictionary = (entry as Dictionary).get("state", {})
		if state.get("gone", false):
			_where.erase(id)
			_kinds.erase(id)
			_states.erase(id)
			continue
		_kinds[id] = str((entry as Dictionary).get("kind", ""))
		_states[id] = state
		_where[id] = Vector2(float(state.get("x", 0.0)), float(state.get("y", 0.0)))


static func _summary(entries: Array) -> Array:
	var summary: Array = []
	for entry: Dictionary in entries:
		var line: Dictionary = {"id": int(entry.get("id", 0)), "kind": str(entry.get("kind", ""))}
		var state: Dictionary = entry.get("state", {})
		for key: String in [
			"closed", "dead", "searched", "armed", "gone", "def", "name", "h", "st", "rs", "ps"
		]:
			if state.has(key):
				line[key] = state[key]
		# Where a moving thing is, as the server says: the runner measures speed by it.
		if line["kind"] == String(SightLedger.DELVER) or line["kind"] == "creature":
			line["x"] = state.get("x", 0.0)
			line["y"] = state.get("y", 0.0)
		summary.append(line)
	return summary


func _on_refused(reason: String) -> void:
	_say("refused", {"reason": reason})
	_finish("refused")


func _finish(how: String) -> void:
	if is_queued_for_deletion():
		return
	_say("voices", {"heard": _voices})
	_say("finished", {"how": how, "tiles": _tiles})
	_link.leave()
	queue_free()
	get_tree().quit(0)


func _say(event: String, fields: Dictionary) -> void:
	var line: Dictionary = {"t": snappedf(_clock, 0.01), "event": event}
	line.merge(fields)
	print("PROBE " + JSON.stringify(line))
