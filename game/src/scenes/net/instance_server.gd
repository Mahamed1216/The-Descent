class_name InstanceServer
extends Node2D
## One instance, run by the game itself with no screen (decision 0053).
##
## It builds a floor from a seed it never shares, lets in the players whose tickets it can check,
## and runs them on it: their movement through Netfox, their doors, and the light and sight of
## every one of them. Each player is then told what they can see, and nothing else.
##
## Started from the command line, headless:
##   Godot --headless --path game res://src/scenes/net/instance_server.tscn -- \
##       --instance=<id> --seed=<number> [--floor=1] [--port=7777] [--lights=off]
## with the ticket secret in [constant SECRET_VARIABLE]. Without the secret it will not start.
## [code]--lights=off[/code] puts out the floor's own lamps, for tests that need the dark.
##
## Milestone 11b: movement, doors, light and sight. Creatures, loot, traps and the way out come
## on in 11d; matchmaking, entrances far apart and reconnecting in 11c.

## The player's machine is told this many times a second at most what they can see.
const FEED_EVERY_TICKS: int = 2
## And what they see is taken into memory at least this often, in looks, though nothing moved:
## lights move with the players carrying them.
const REMEMBER_EVERY_LOOKS: int = 4

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 18
## Where the secret tickets are signed with comes from.
const SECRET_VARIABLE: String = "DESCENT_INSTANCE_SECRET"
## How long a player has to present a ticket after connecting, in seconds.
const AUTH_SECONDS: float = 5.0
## A door is reached from a little further than offline: the server's delver is where its player
## was a moment ago.
const REACH_SLACK: float = 32.0
## How far apart players who come in together are stood, in pixels: far enough that one's glow
## never shows the other.
const SPAWN_SPACING: float = 128.0

const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"

## Where in the instance's numbering each kind of thing starts.
const DOOR_IDS: int = 10_000
const LIGHT_IDS: int = 20_000
const PROP_IDS: int = 30_000
const DELVER_IDS: int = 1_000_000

var instance_id: String = ""
var run_seed: int = 0
var floor_number: int = 1
var port: int = DEFAULT_PORT
var lamps_lit: bool = true

var _secret: PackedByteArray = PackedByteArray()
var _config: FloorConfig = null
var _plan: FloorPlan = null
var _ground: GroundGrid = null
var _built: FloorBuilder.Built = null
var _profile: VisionProfile = null

## What can be seen that stays where it is: doors, the floor's lamps, its furniture.
var _lasting: Array[SightLedger.Thing] = []
## Doors by their id in the feed.
var _doors: Dictionary = {}
## Each player's delver, sight and the two things others see of them, by peer.
var _delvers: Dictionary = {}
var _ledgers: Dictionary = {}
var _bodies: Dictionary = {}
var _glows: Dictionary = {}
## Who each authenticated peer is, by peer, until they come in; and which peer each account is.
var _admitted: Dictionary = {}
var _accounts: Dictionary = {}
var _next_delver_id: int = DELVER_IDS
var _spawned: int = 0
var _ticks: int = 0
var _looks: int = 0

@onready var _world: Node2D = $World
@onready var _visibility: VisibilityController = $World/Visibility
@onready var _delvers_node: Node2D = $World/Delvers
@onready var _feed: SightFeed = $Feed


func _ready() -> void:
	var problem: String = _read_arguments()
	if problem.is_empty():
		problem = _build_floor()
	if problem.is_empty():
		problem = _listen()
	if not problem.is_empty():
		Log.error("Instance", problem)
		printerr("INSTANCE FAILED: %s" % problem)
		get_tree().quit(2)
		return
	_feed.door_asked.connect(_on_door_asked)
	NetworkTime.after_tick_loop.connect(_on_ticks)
	print("INSTANCE READY port=%d instance=%s" % [port, instance_id])


## Reads what to run from the command line and the secret from the environment. What was wrong,
## or nothing.
func _read_arguments() -> String:
	for argument in OS.get_cmdline_user_args():
		var value: String = argument.get_slice("=", 1)
		if argument.begins_with("--instance="):
			instance_id = value
		elif argument.begins_with("--seed="):
			run_seed = value.to_int()
		elif argument.begins_with("--floor="):
			floor_number = maxi(1, value.to_int())
		elif argument.begins_with("--port="):
			port = clampi(value.to_int(), 1024, 65535)
		elif argument == "--lights=off":
			lamps_lit = false
	_secret = OS.get_environment(SECRET_VARIABLE).to_utf8_buffer()
	if instance_id.is_empty():
		return "no --instance given"
	if _secret.size() < InstanceTicket.MIN_SECRET_BYTES:
		return (
			"%s is missing or shorter than %d bytes"
			% [SECRET_VARIABLE, InstanceTicket.MIN_SECRET_BYTES]
		)
	return ""


## Generates and builds the floor. What went wrong, or nothing.
func _build_floor() -> String:
	_config = BiomeLadder.load_default().config_for(floor_number)
	var result: FloorGenerator.Result = FloorGenerator.generate(
		_config, DeterministicRng.new(run_seed).derive("dungeon"), floor_number, run_seed
	)
	if not result.is_ok():
		return "the floor would not generate: %s" % ", ".join(result.problems)
	_plan = result.plan
	# How each player sees. The controller itself only keeps the floor's walls and lights: it has
	# no viewer, and its scene gives it no glow of its own to light the floor's origin with.
	_profile = load("res://src/resources/vision/default_vision_profile.tres") as VisionProfile
	_built = FloorBuilder.build_for_instance(_plan, _config, _world, _visibility)
	_ground = GroundGrid.new(FloorBuilder.shape_of(_plan, _config))
	if not lamps_lit:
		for lamp in _built.torches:
			lamp.lit = false
	_list_lasting_things()
	Log.info("Instance", "%s: %s" % [instance_id, _plan.describe()])
	return ""


## Opens the instance to players. What went wrong, or nothing.
func _listen() -> String:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: int = peer.create_server(port, MAX_PLAYERS)
	if error != OK:
		return "could not listen on port %d (%s)" % [port, error_string(error)]
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	# No player may speak to another through the server: every word goes through the feed.
	api.server_relay = false
	# Nobody is let in until their ticket is checked; until then they can send nothing at all.
	api.auth_timeout = AUTH_SECONDS
	api.auth_callback = _on_auth
	api.peer_connected.connect(_on_peer_connected)
	api.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.multiplayer_peer = peer
	return ""


## A connecting player's ticket, in [param data]. Lets them in, or shows them the door.
func _on_auth(peer: int, data: PackedByteArray) -> void:
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	var checked: InstanceTicket.Checked = InstanceTicket.check(
		data.get_string_from_utf8(), _secret, instance_id, int(Time.get_unix_time_from_system())
	)
	var refusal: String = checked.refusal
	if checked.is_ok() and _accounts.has(checked.ticket.account_id):
		refusal = "already_here"
	elif checked.is_ok() and _delvers.size() + _admitted.size() >= MAX_PLAYERS:
		refusal = "full"
	if not refusal.is_empty():
		Log.info("Instance", "refused peer %d: %s" % [peer, refusal])
		api.disconnect_peer(peer)
		return
	_admitted[peer] = checked.ticket
	_accounts[checked.ticket.account_id] = peer
	api.send_auth(peer, "ok".to_utf8_buffer())
	api.complete_auth(peer)


func _on_peer_connected(peer: int) -> void:
	var ticket: InstanceTicket = _admitted.get(peer, null)
	if ticket == null:
		(multiplayer as SceneMultiplayer).disconnect_peer(peer)
		return
	_admitted.erase(peer)
	_spawn(peer, ticket)


func _on_peer_disconnected(peer: int) -> void:
	var ticket: InstanceTicket = _admitted.get(peer, null)
	if ticket != null:
		_accounts.erase(ticket.account_id)
		_admitted.erase(peer)
	if not _delvers.has(peer):
		return
	var delver: NetDelver = _delvers[peer]
	Log.info("Instance", "%s left" % delver.username)
	_accounts.erase(delver.account_id)
	var gone: Array[int] = [
		(_bodies[peer] as SightLedger.Thing).id, (_glows[peer] as SightLedger.Thing).id
	]
	_delvers.erase(peer)
	_ledgers.erase(peer)
	_bodies.erase(peer)
	_glows.erase(peer)
	delver.queue_free()
	# Whoever could see them sees them go.
	for other: int in _ledgers.keys():
		var news: SightLedger.News = SightLedger.News.new()
		for id in gone:
			(_ledgers[other] as SightLedger).forget(id, news)
		if not news.is_empty():
			_feed.send(other, news, NetworkTime.tick)


## Stands the player at [param peer] on the floor, and tells them where.
func _spawn(peer: int, ticket: InstanceTicket) -> void:
	var delver: NetDelver = (load(DELVER_SCENE) as PackedScene).instantiate()
	delver.name = str(peer)
	delver.peer_id = peer
	delver.account_id = ticket.account_id
	delver.username = ticket.username
	delver.position = _spawn_point()
	_delvers_node.add_child(delver)
	_delvers[peer] = delver
	_ledgers[peer] = SightLedger.new()
	var body: SightLedger.Thing = SightLedger.Thing.new(_next_delver_id, SightLedger.DELVER)
	var glow: SightLedger.Thing = SightLedger.Thing.new(_next_delver_id + 1, SightLedger.GLOW)
	glow.light = delver.get_torch().get_light_source()
	_next_delver_id += 2
	_bodies[peer] = body
	_glows[peer] = glow
	# What the player is told of the floor: which, and how deep. Never its seed or its plan.
	(
		_feed
		. welcome
		. rpc_id(
			peer,
			{
				"peer": peer,
				"x": delver.position.x,
				"y": delver.position.y,
				"name": delver.username,
				"floor": floor_number,
				"biome": _config.biome_name,
				"tile": _config.tile_size,
			}
		)
	)
	Log.info("Instance", "%s came in as peer %d" % [delver.username, peer])


## Where the next player to come in stands: about the entrance, each a little apart.
func _spawn_point() -> Vector2:
	var index: int = _spawned
	_spawned += 1
	if index == 0:
		return _plan.entrance_position
	var angle: float = TAU * float(index - 1) / 6.0
	return _plan.entrance_position + Vector2.from_angle(angle) * SPAWN_SPACING


## Every network tick loop: after the delvers have moved, each player is told what they see.
func _on_ticks() -> void:
	_ticks += 1
	if _ticks % FEED_EVERY_TICKS != 0 or _delvers.is_empty():
		return
	_looks += 1
	var remember: bool = _looks % REMEMBER_EVERY_LOOKS == 0
	_refresh_passing_things()
	for thing in _lasting:
		if thing.kind == SightLedger.DOOR:
			var door: Door = _doors[thing.id]
			thing.state["closed"] = door.closed
			thing.state["locked"] = door.locked
	var segments: PackedVector2Array = _visibility.get_segments()
	var version: int = _visibility.get_walls_version()
	var shared: Array[LightSource] = _visibility.get_lights()
	for peer: int in _delvers.keys():
		var delver: NetDelver = _delvers[peer]
		# The floor's lamps and every torch, and of glows only the viewer's own.
		var lights: Array[LightSource] = shared.duplicate()
		lights.append(delver.glow)
		var news: SightLedger.News = (_ledgers[peer] as SightLedger).look(
			delver.global_position,
			_profile,
			segments,
			lights,
			version,
			_ground,
			_things_for(peer),
			remember
		)
		_feed.send(peer, news, NetworkTime.tick)


## Everything [param peer] could see, but themselves.
func _things_for(peer: int) -> Array[SightLedger.Thing]:
	var things: Array[SightLedger.Thing] = _lasting.duplicate()
	for other: int in _bodies.keys():
		if other != peer:
			things.append(_bodies[other])
			things.append(_glows[other])
	return things


## Where each player is and what they look like, for whoever sees them.
func _refresh_passing_things() -> void:
	for peer: int in _delvers.keys():
		var delver: NetDelver = _delvers[peer]
		var body: SightLedger.Thing = _bodies[peer]
		body.points = delver.sight_points()
		body.state = {
			"x": delver.global_position.x,
			"y": delver.global_position.y,
			"vx": delver.velocity.x,
			"vy": delver.velocity.y,
			"f": int(delver.facing),
			"t": delver.torch_lit,
			"name": delver.username,
		}
		var torch: Torch = delver.get_torch()
		(_glows[peer] as SightLedger.Thing).state = {
			"x": torch.global_position.x,
			"y": torch.global_position.y,
			"r": torch.radius,
			"c": torch.colour,
			"e": torch.energy,
		}


## A player asks to open or shut a door. Done if they are in reach of a door they were shown;
## otherwise they are told why not.
func _on_door_asked(peer: int, door_id: int) -> void:
	var delver: NetDelver = _delvers.get(peer, null)
	var door: Door = _doors.get(door_id, null)
	if delver == null:
		return
	# A door the player was never shown is, to them, no door at all.
	if door == null or not (_ledgers[peer] as SightLedger).knows(door_id):
		return
	var reach: float = NetDelver.REACH + REACH_SLACK
	if door.interaction_point(delver.global_position).distance_to(delver.global_position) > reach:
		_feed.tell.rpc_id(peer, "Too far away.")
		return
	if door.closed and door.locked:
		_feed.tell.rpc_id(peer, door.refusal())
		return
	door.closed = not door.closed


## Lists the doors, lamps and furniture, once, as things players can see.
func _list_lasting_things() -> void:
	for index in _built.doors.size():
		var door: Door = _built.doors[index]
		var thing: SightLedger.Thing = SightLedger.Thing.new(
			DOOR_IDS + index, SightLedger.DOOR, true
		)
		thing.points = _door_points(door)
		var panel: Rect2 = door.panel
		thing.state = {
			"x": door.global_position.x,
			"y": door.global_position.y,
			"side": door.side,
			"panel": panel,
			"closed": door.closed,
			"locked": door.locked,
		}
		_doors[thing.id] = door
		_lasting.append(thing)
	for index in _built.torches.size():
		var lamp: Torch = _built.torches[index]
		var thing: SightLedger.Thing = SightLedger.Thing.new(
			LIGHT_IDS + index, SightLedger.LIGHT, true
		)
		thing.light = lamp.get_light_source()
		thing.state = {
			"x": lamp.global_position.x,
			"y": lamp.global_position.y,
			"r": lamp.radius,
			"c": lamp.colour,
			"e": lamp.energy,
			"sconce": lamp is WallSconce,
			"lit": lamp.lit,
		}
		_lasting.append(thing)
	var index: int = 0
	for room in _plan.rooms:
		var origin: Vector2 = _plan.cell_origin(room.cell)
		for placement in room.definition.prop_points:
			var thing: SightLedger.Thing = SightLedger.Thing.new(
				PROP_IDS + index, SightLedger.PROP, true
			)
			var at: Vector2 = origin + placement.position
			var footprint: Rect2 = placement.footprint()
			thing.points = PackedVector2Array([at, at + Vector2(0.0, -12.0)])
			if footprint.has_area():
				var area: Rect2 = Rect2(origin + footprint.position, footprint.size).grow(-4.0)
				thing.points.append_array([area.position, area.end, area.get_center()])
			thing.state = {
				"prop": String(placement.definition.id),
				"x": at.x,
				"y": at.y,
				"flip": placement.flip,
			}
			_lasting.append(thing)
			index += 1


## Where a door is looked for: just outside each face, along it. Shut, the panel is solid, and
## nothing inside a solid is ever in sight.
static func _door_points(door: Door) -> PackedVector2Array:
	var leaf: Rect2 = Rect2(door.global_position + door.panel.position, door.panel.size)
	var points: PackedVector2Array = PackedVector2Array()
	var across: bool = leaf.size.x > leaf.size.y
	for share: float in [0.2, 0.5, 0.8]:
		if across:
			var x: float = leaf.position.x + leaf.size.x * share
			points.append_array([Vector2(x, leaf.position.y - 2.0), Vector2(x, leaf.end.y + 2.0)])
		else:
			var y: float = leaf.position.y + leaf.size.y * share
			points.append_array([Vector2(leaf.position.x - 2.0, y), Vector2(leaf.end.x + 2.0, y)])
	return points
