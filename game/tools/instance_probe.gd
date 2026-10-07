extends Node2D
## A scripted player for testing an instance server (decision 0053): it joins with a ticket,
## follows a list of steps instead of a keyboard ([ScriptedPlayer]), and prints everything the
## server tells it, one JSON line each, for a runner to judge.
##
##   Godot --headless --path game res://tools/instance_probe.tscn -- \
##       --join=127.0.0.1:17777 --ticket=<ticket> --steps=<steps>
##
## The ticket may come from DESCENT_TICKET instead of the command line. A door step asks for the
## nearest door the probe was shown, wherever it is, so the server's answer can be judged too.

const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"
## How often the probe says where its own delver is, in seconds.
const POSITION_EVERY: float = 0.5
## The longest a probe runs, whatever its steps say.
const LIMIT_SECONDS: float = 90.0

var _steps: PackedStringArray = PackedStringArray()
var _clock: float = 0.0
var _since_position: float = 0.0
var _delver: NetDelver = null
var _doors: Dictionary = {}
var _tiles: int = 0

@onready var _feed: SightFeed = $Feed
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
	var where: Dictionary = InstanceLink.parse_address(address)
	if int(where["port"]) == 0 or ticket.is_empty():
		_say("refused", {"reason": "no --join or ticket"})
		get_tree().quit(2)
		return
	_link.joined.connect(func(peer: int) -> void: _say("joined", {"peer": peer}))
	_link.refused.connect(_on_refused)
	_link.lost.connect(func() -> void: _finish("lost"))
	_feed.welcomed.connect(_on_welcomed)
	_feed.ground_shown.connect(_on_ground)
	_feed.things_appeared.connect(_on_appeared)
	_feed.things_changed.connect(_on_changed)
	_feed.things_moved.connect(_on_moved)
	_feed.things_vanished.connect(
		func(ids: PackedInt32Array) -> void: _say("vanished", {"ids": Array(ids)})
	)
	_feed.told.connect(func(text: String) -> void: _say("told", {"text": text}))
	_player.stepped.connect(func(step: String) -> void: _say("step", {"step": step}))
	_player.door_wanted.connect(_ask_nearest_door)
	_player.leave_wanted.connect(_leave)
	_player.finished.connect(func() -> void: _finish("done"))
	var error: int = _link.join(str(where["host"]), int(where["port"]), ticket)
	if error != OK:
		_on_refused(error_string(error))


func _process(delta: float) -> void:
	_clock += delta
	if _clock > LIMIT_SECONDS:
		_finish("limit")
		return
	if _delver == null:
		return
	_since_position += delta
	if _since_position >= POSITION_EVERY:
		_since_position = 0.0
		_say("position", {"x": _delver.global_position.x, "y": _delver.global_position.y})


## Leaves on purpose: the server lets the delver go at once rather than holding it.
func _leave() -> void:
	_say("leaving", {})
	_feed.leave.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
	await get_tree().create_timer(0.3).timeout
	_finish("left")


func _ask_nearest_door() -> void:
	var best: int = -1
	var best_distance: float = INF
	for id: int in _doors.keys():
		var distance: float = (_doors[id] as Vector2).distance_to(_delver.global_position)
		if distance < best_distance:
			best = id
			best_distance = distance
	_say("asked_door", {"id": best, "distance": best_distance})
	if best != -1:
		_feed.ask_door.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, best)


func _on_welcomed(facts: Dictionary) -> void:
	_say("welcome", {"facts": facts.keys(), "name": facts.get("name", "")})
	var peer: int = int(facts.get("peer", 0))
	_delver = (load(DELVER_SCENE) as PackedScene).instantiate()
	_delver.name = str(peer)
	_delver.peer_id = peer
	_delver.position = Vector2(float(facts.get("x", 0.0)), float(facts.get("y", 0.0)))
	_delvers.add_child(_delver)
	# Once Netfox's clock agrees with the server's, the steps begin.
	if not NetworkTime.is_initial_sync_done():
		await NetworkTime.after_sync
	_say("synced", {})
	_player.play(_delver, _steps)


func _on_ground(_tiles_shown: PackedInt32Array, kinds: PackedByteArray) -> void:
	_tiles += kinds.size()
	_say("ground", {"count": kinds.size(), "total": _tiles})


func _on_appeared(entries: Array) -> void:
	_note_doors(entries)
	_say("appeared", {"things": _summary(entries)})


func _on_changed(entries: Array) -> void:
	_note_doors(entries)
	_say("changed", {"things": _summary(entries)})


func _on_moved(tick: int, entries: Array) -> void:
	_say("moved", {"tick": tick, "things": _summary(entries)})


func _note_doors(entries: Array) -> void:
	for entry: Dictionary in entries:
		if entry.get("kind") == SightLedger.DOOR:
			var state: Dictionary = entry.get("state", {})
			_doors[int(entry["id"])] = Vector2(
				float(state.get("x", 0.0)), float(state.get("y", 0.0))
			)


static func _summary(entries: Array) -> Array:
	var summary: Array = []
	for entry: Dictionary in entries:
		var line: Dictionary = {"id": int(entry.get("id", 0)), "kind": str(entry.get("kind", ""))}
		var state: Dictionary = entry.get("state", {})
		if state.has("closed"):
			line["closed"] = state["closed"]
		# Where a moving thing is, as the server says: the runner measures speed by it.
		if line["kind"] == String(SightLedger.DELVER):
			line["x"] = state.get("x", 0.0)
			line["y"] = state.get("y", 0.0)
			line["name"] = state.get("name", "")
		summary.append(line)
	return summary


func _on_refused(reason: String) -> void:
	_say("refused", {"reason": reason})
	_finish("refused")


func _finish(how: String) -> void:
	if is_queued_for_deletion():
		return
	_say("finished", {"how": how, "tiles": _tiles})
	_link.leave()
	queue_free()
	get_tree().quit(0)


func _say(event: String, fields: Dictionary) -> void:
	var line: Dictionary = {"t": snappedf(_clock, 0.01), "event": event}
	line.merge(fields)
	print("PROBE " + JSON.stringify(line))
