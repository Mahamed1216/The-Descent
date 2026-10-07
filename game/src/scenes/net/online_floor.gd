class_name OnlineFloor
extends Node2D
## A floor played online, on a player's machine (decision 0053).
##
## Joins an instance server with a ticket, and from then on shows the player what the server says
## they can see and nothing else: the ground a tile at a time as it is first seen ([KnownStone]),
## and the doors, lamps, furniture and other players in sight ([SeenThings]). The player's own
## delver ([NetDelver]) is steered at once and corrected by the server. The darkness on screen is
## worked out from what the machine knows, by the same rules as offline, and the 3D view draws it
## all as it draws a floor offline.
##
## Milestone 11b: walking, torches, doors and sight. Joined from the command line for now, with
## [code]--join=host:port --ticket=...[/code] (or [code]DESCENT_JOIN[/code] and
## [code]DESCENT_TICKET[/code]); matchmaking hands the game both in 11c.

const SCENE: String = "res://src/scenes/net/online_floor.tscn"
const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"

## How long a message from the server stays on screen, in seconds.
const MESSAGE_SECONDS: float = 3.0
## How long a lost connection is tried again, and how often, finding the way back to the delver
## the server holds: a little less than it holds it.
const REJOIN_TRYING_MS: int = 80_000
const REJOIN_EVERY: float = 3.0

## In a development build, pictures are kept this often, in seconds, when asked for.
const CAPTURE_EVERY: float = 1.5

## Where to join, set by whatever sends the game here: {"host", "port", "ticket"}.
static var pending: Dictionary = {}

var _delver: NetDelver = null
var _view: WorldView = null
var _message_left: float = 0.0

## Where a development run keeps its pictures, and when the next is due.
var _capture_dir: String = ""
var _capture_left: float = 0.0
var _captured: int = 0
## Whether the player is leaving on purpose, so a lost connection is not a drop to come back from.
var _leaving: bool = false

@onready var _visibility: VisibilityController = $World/Visibility
@onready var _stone: KnownStone = $World/Stone
@onready var _things: SeenThings = $World/Things
@onready var _delvers: Node2D = $World/Delvers
@onready var _feed: SightFeed = $Feed
@onready var _link: InstanceLink = $Link
@onready var _status: PixelLabel = %Status
@onready var _message: PixelLabel = %Message
@onready var _prompt: PixelLabel = %Prompt


## Where the command line asks the game to join, or nothing: {"host", "port", "ticket"}.
static func asked_on_command_line() -> Dictionary:
	var address: String = OS.get_environment("DESCENT_JOIN")
	var ticket: String = OS.get_environment("DESCENT_TICKET")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--join="):
			address = argument.substr(7)
		elif argument.begins_with("--ticket="):
			ticket = argument.substr(9)
	var where: Dictionary = InstanceLink.parse_address(address)
	if int(where["port"]) == 0 or ticket.is_empty():
		return {}
	where["ticket"] = ticket
	return where


func _ready() -> void:
	var target: Dictionary = pending if not pending.is_empty() else asked_on_command_line()
	pending = {}
	_feed.welcomed.connect(_on_welcomed)
	_feed.ground_shown.connect(_stone.learn)
	_feed.things_appeared.connect(_things.appear)
	_feed.things_changed.connect(_things.change)
	_feed.things_moved.connect(_things.move)
	_feed.things_vanished.connect(_things.vanish)
	_feed.told.connect(_show_message)
	_stone.piece_built.connect(_on_piece_built)
	_link.refused.connect(_on_refused)
	_link.lost.connect(_on_lost)
	if target.is_empty():
		_status.text = "No instance to join."
		return
	_status.text = "Entering the dark..."
	var error: int = _link.join(str(target["host"]), int(target["port"]), str(target["ticket"]))
	if error != OK:
		_on_refused(error_string(error))


func _process(delta: float) -> void:
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_message.text = ""
	var door: Door = _door_in_reach()
	_prompt.text = "" if door == null else door.get_prompt(_delver)
	if not _capture_dir.is_empty() and _delver != null:
		_capture_left -= delta
		if _capture_left <= 0.0:
			_capture_left = CAPTURE_EVERY
			_capture()


## The server says who the player is and where they stand: their delver comes in, and the floor is
## drawn from nothing, to grow as they see it.
func _on_welcomed(facts: Dictionary) -> void:
	var peer: int = int(facts.get("peer", 0))
	if peer != multiplayer.get_unique_id() or _delver != null:
		return
	var config: FloorConfig = BiomeLadder.load_default().config_for(int(facts.get("floor", 1)))
	_delver = (load(DELVER_SCENE) as PackedScene).instantiate()
	_delver.name = str(peer)
	_delver.peer_id = peer
	_delver.username = str(facts.get("name", ""))
	_delver.position = Vector2(float(facts.get("x", 0.0)), float(facts.get("y", 0.0)))
	_delvers.add_child(_delver)
	_visibility.set_viewer(_delver)
	if WorldView.is_enabled():
		WorldMaterials.tint_stone(config.stone_tint)
		_view = WorldView.new()
		_view.name = "WorldView"
		add_child(_view)
		var containers: Array[Node2D] = [_things, _delvers]
		_view.show_floor(self, containers, FloorShape.new(), _visibility, _delver)
	_status.text = ""
	_show_message("%s, floor %d" % [config.biome_name, int(facts.get("floor", 1))])
	Log.info("Online", "in as %s, peer %d" % [_delver.username, peer])
	if OS.is_debug_build():
		_start_development_run()


## A development build may be played from the command line instead of the keyboard, with
## [code]--steps=[/code] as [ScriptedPlayer] reads them, and pictures kept every so often in
## [code]--capture=<folder>[/code]. With steps, the game quits when they end.
func _start_development_run() -> void:
	var steps: PackedStringArray = PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--steps="):
			steps = argument.substr(8).split(",", false)
		elif argument.begins_with("--capture="):
			_capture_dir = argument.substr(10)
			DirAccess.make_dir_recursive_absolute(_capture_dir)
	if steps.is_empty():
		return
	var player: ScriptedPlayer = ScriptedPlayer.new()
	player.name = "ScriptedPlayer"
	add_child(player)
	player.door_wanted.connect(_ask_door)
	player.leave_wanted.connect(leave)
	player.finished.connect(func() -> void: get_tree().quit(0))
	if not NetworkTime.is_initial_sync_done():
		await NetworkTime.after_sync
	player.play(_delver, steps)


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var path: String = "%s/online_%02d.png" % [_capture_dir, _captured]
	get_viewport().get_texture().get_image().save_png(path)
	_captured += 1


func _on_piece_built(piece: Vector2i, shape: FloorShape) -> void:
	if _view != null:
		_view.show_piece(piece, shape, _stone.known_bounds())


func _unhandled_input(event: InputEvent) -> void:
	if _delver == null:
		if event.is_action_pressed("pause"):
			SceneRouter.goto_main_menu()
		return
	if event.is_action_pressed("torch_toggle"):
		_delver.get_input().toggle_torch()
	elif event.is_action_pressed("interact"):
		_ask_door()
	elif event.is_action_pressed("pause"):
		leave()


## Leaves the instance on purpose. The server lets the delver go at once, as abandoning is, rather
## than holding it for a connection that is not coming back; the instance goes on without them.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	if _delver != null:
		_feed.leave.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
		# A moment for the word to go before the connection does.
		await get_tree().create_timer(0.3).timeout
	_link.leave()
	SceneRouter.goto_main_menu()


## Asks the server to open or shut the door in reach, if there is one. The server decides.
func _ask_door() -> void:
	var door: Door = _door_in_reach()
	if door == null:
		return
	for id: int in _things.doors().keys():
		if _things.doors()[id] == door:
			_feed.ask_door.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, id)
			return


## The door the player could reach to open now, if any: the best in front of them, as offline.
func _door_in_reach() -> Door:
	if _delver == null:
		return null
	var doors: Array = _things.doors().values()
	var points: PackedVector2Array = PackedVector2Array()
	for door: Door in doors:
		points.append(door.interaction_point(_delver.global_position))
	var index: int = InteractionSelector.pick_best_index(
		_delver.global_position, _delver.get_facing_vector(), points, NetDelver.REACH
	)
	return null if index == InteractionSelector.NONE else doors[index]


func _show_message(text: String) -> void:
	_message.text = text
	_message_left = MESSAGE_SECONDS


func _on_refused(reason: String) -> void:
	_status.text = "The way in was refused (%s)." % reason
	await get_tree().create_timer(3.0).timeout
	SceneRouter.goto_main_menu()


## The connection is lost. The delver stands where it was, held for a minute and a half, and a
## fresh ticket for the same instance picks it up again: the server gives one to a player still
## held in an instance (decision 0054). Asked for every few seconds until then.
func _on_lost() -> void:
	if _leaving:
		return
	_status.text = "The connection to the dark was lost. Finding the way back..."
	var until: int = Time.get_ticks_msec() + REJOIN_TRYING_MS
	while Time.get_ticks_msec() < until and is_inside_tree():
		await get_tree().create_timer(REJOIN_EVERY).timeout
		var seat: Dictionary = await Online.play()
		if not seat.has("error"):
			pending = seat
			SceneRouter.goto(SCENE)
			return
	_status.text = "The way back was lost."
	await get_tree().create_timer(3.0).timeout
	SceneRouter.goto_main_menu()


func _exit_tree() -> void:
	WorldMaterials.tint_stone(Color.WHITE)
