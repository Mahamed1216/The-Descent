class_name InstanceServer
extends Node2D
## One instance, run by the game itself with no screen (decisions 0053 and 0054).
##
## It builds a floor from a seed it never shares, lets in the players whose tickets it can check,
## and runs them on it: their movement through Netfox, their doors, and the light and sight of
## every one of them. Each player is told what they can see, and nothing else.
##
## Parties come in at six entrances far apart, each at the free one farthest from the parties
## inside, during the instance's first minutes only ([InstanceRoster]). A player whose connection
## drops is held where they stood for ninety seconds; a fresh ticket picks them up again. Once its
## window has closed and nobody is in it or held, the instance ends itself. What happens to each
## player is reported to the service ([InstanceReporter]).
##
## Started by the service's launcher, or from the command line, headless:
##   Godot --headless --path game res://src/scenes/net/instance_server.tscn -- \
##       --instance=<id> --seed=<number> [--floor=1] [--port=7777] [--window=240] [--lights=off]
## with the ticket secret in [constant SECRET_VARIABLE]. Without the secret it will not start.
## [code]--lights=off[/code] puts out the floor's own lamps, for tests that need the dark.
##
## Creatures, loot, traps and the way out come on in milestone 11d.

## The player's machine is told this many times a second at most what they can see.
const FEED_EVERY_TICKS: int = 2
## And what they see is taken into memory at least this often, in looks, though nothing moved:
## lights move with the players carrying them.
const REMEMBER_EVERY_LOOKS: int = 4

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 18
const ENTRANCES: int = 6
## How long the instance takes new parties, in seconds, unless told otherwise.
const DEFAULT_WINDOW: float = 240.0
## Where the secret tickets are signed with comes from.
const SECRET_VARIABLE: String = "DESCENT_INSTANCE_SECRET"
## How long a player has to present a ticket after connecting, in seconds.
const AUTH_SECONDS: float = 5.0
## A door is reached from a little further than offline: the server's delver is where its player
## was a moment ago.
const REACH_SLACK: float = 32.0
## How far apart members of a party come in, about their entrance, in pixels.
const PARTY_SPACING: float = 72.0
## How often holds and the end are looked at, in seconds.
const CHECK_EVERY: float = 1.0

const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"
const DELVER_IDS: int = 1_000_000

var instance_id: String = ""
var run_seed: int = 0
var floor_number: int = 1
var port: int = DEFAULT_PORT
var lamps_lit: bool = true
var window_seconds: float = DEFAULT_WINDOW

var _secret: PackedByteArray = PackedByteArray()
var _config: FloorConfig = null
var _plan: FloorPlan = null
var _ground: GroundGrid = null
var _profile: VisionProfile = null
var _things: InstanceThings = null
var _roster: InstanceRoster = null
var _entrances: PackedVector2Array = PackedVector2Array()

## Each player's delver, what they see, the two things others see of them and their party, by
## account: while they are connected, and while they are held.
var _delvers: Dictionary = {}
var _ledgers: Dictionary = {}
var _bodies: Dictionary = {}
var _glows: Dictionary = {}
var _parties: Dictionary = {}
## Which account each connected peer is, and each connected account's peer.
var _peer_account: Dictionary = {}
var _account_peer: Dictionary = {}
## Tickets checked, by peer, until that peer is in.
var _admitted: Dictionary = {}
var _next_delver_id: int = DELVER_IDS
var _ticks: int = 0
var _looks: int = 0
## Seconds since the instance opened.
var _clock: float = 0.0
var _since_check: float = 0.0
var _over: bool = false

@onready var _world: Node2D = $World
@onready var _visibility: VisibilityController = $World/Visibility
@onready var _delvers_node: Node2D = $World/Delvers
@onready var _feed: SightFeed = $Feed
@onready var _reporter: InstanceReporter = $Reporter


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
	_reporter.setup(instance_id)
	_feed.door_asked.connect(_on_door_asked)
	_feed.leave_asked.connect(_on_leave_asked)
	NetworkTime.after_tick_loop.connect(_on_ticks)
	print("INSTANCE READY port=%d instance=%s" % [port, instance_id])


func _process(delta: float) -> void:
	_clock += delta
	_since_check += delta
	if _since_check < CHECK_EVERY or _over:
		return
	_since_check = 0.0
	# Held too long: gone, and the run with them, as abandoning is.
	for account in _roster.expired(_clock):
		_remove(account)
	if _roster.is_over(_clock, _account_peer.size()):
		_finish()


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
		elif argument.begins_with("--window="):
			window_seconds = clampf(value.to_float(), 5.0, 3600.0)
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


## Generates and builds the floor, and chooses its entrances. What went wrong, or nothing.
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
	var built: FloorBuilder.Built = FloorBuilder.build_for_instance(
		_plan, _config, _world, _visibility
	)
	_ground = GroundGrid.new(FloorBuilder.shape_of(_plan, _config))
	if not lamps_lit:
		for lamp in built.torches:
			lamp.lit = false
	_things = InstanceThings.of(built, _plan)
	var rooms: PackedInt32Array = EntrancePicker.pick(_plan, ENTRANCES)
	_entrances = EntrancePicker.positions(_plan, rooms)
	_roster = InstanceRoster.new(_plan, rooms, 0.0)
	_roster.window_seconds = window_seconds
	Log.info("Instance", "%s: %s, %d entrances" % [instance_id, _plan.describe(), rooms.size()])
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
	if checked.is_ok():
		var ticket: InstanceTicket = checked.ticket
		if _account_peer.has(ticket.account_id):
			refusal = "already_here"
		elif _peer_account.size() + _admitted.size() >= MAX_PLAYERS:
			refusal = InstanceRoster.FULL
		else:
			refusal = _roster.refusal(ticket.account_id, _party_of(ticket), _clock)
	if not refusal.is_empty() or _over:
		Log.info("Instance", "refused peer %d: %s" % [peer, refusal if not _over else "over"])
		api.disconnect_peer(peer)
		return
	_admitted[peer] = checked.ticket
	api.send_auth(peer, "ok".to_utf8_buffer())
	api.complete_auth(peer)


func _on_peer_connected(peer: int) -> void:
	var ticket: InstanceTicket = _admitted.get(peer, null)
	_admitted.erase(peer)
	if ticket == null:
		(multiplayer as SceneMultiplayer).disconnect_peer(peer)
		return
	_peer_account[peer] = ticket.account_id
	_account_peer[ticket.account_id] = peer
	if _roster.is_held(ticket.account_id):
		_rejoin(peer, ticket)
	else:
		_arrive(peer, ticket)


## Their connection lost, a player is held where they stood: their delver stays, unable to act,
## and others go on seeing it.
func _on_peer_disconnected(peer: int) -> void:
	_admitted.erase(peer)
	var account: String = _peer_account.get(peer, "")
	if account.is_empty():
		return
	_peer_account.erase(peer)
	_account_peer.erase(account)
	if not _delvers.has(account):
		return
	_roster.hold(account, _parties.get(account, account), {}, _clock)
	_reporter.report("dropped", account)
	Log.info("Instance", "%s dropped, held" % (_delvers[account] as NetDelver).username)


## A player leaves on purpose: gone at once, as abandoning is.
func _on_leave_asked(peer: int) -> void:
	var account: String = _peer_account.get(peer, "")
	if account.is_empty():
		return
	_peer_account.erase(peer)
	_account_peer.erase(account)
	_remove(account)
	(multiplayer as SceneMultiplayer).disconnect_peer(peer)


## A player new to the instance comes in at their party's entrance.
func _arrive(peer: int, ticket: InstanceTicket) -> void:
	var party: String = _party_of(ticket)
	var place: Vector2i = _roster.arrive(party)
	var at: Vector2 = _entrances[clampi(place.x, 0, _entrances.size() - 1)]
	if place.y > 0:
		at += Vector2.from_angle(TAU * float(place.y - 1) / 6.0) * PARTY_SPACING
	var account: String = ticket.account_id
	_parties[account] = party
	_bodies[account] = SightLedger.Thing.new(_next_delver_id, SightLedger.DELVER)
	_glows[account] = SightLedger.Thing.new(_next_delver_id + 1, SightLedger.GLOW)
	_next_delver_id += 2
	_ledgers[account] = SightLedger.new()
	_stand(peer, ticket, at, {})
	_reporter.report("joined", account)
	Log.info("Instance", "%s came in at entrance %d" % [ticket.username, place.x])


## A held player comes back: a new delver stands where the old one was held, as it was, and they
## are shown again everything they had seen.
func _rejoin(peer: int, ticket: InstanceTicket) -> void:
	var account: String = ticket.account_id
	_roster.take_back(account)
	var held: NetDelver = _delvers.get(account, null)
	var at: Vector2 = held.global_position if held != null else _entrances[0]
	var state: Dictionary = {}
	if held != null:
		state = {"facing": held.facing, "stamina": held.stamina_state, "torch": held.torch_lit}
		held.queue_free()
	# The same memory, shown again from the beginning: the player's machine starts with nothing.
	var old: SightLedger = _ledgers.get(account, null)
	var ledger: SightLedger = SightLedger.new()
	if old != null:
		ledger.explored = old.explored
	_ledgers[account] = ledger
	_stand(peer, ticket, at, state)
	_reporter.report("rejoined", account)
	Log.info("Instance", "%s came back" % ticket.username)


## Stands a delver for [param ticket]'s player at [param at], as [param state] says, and tells
## them where. What they are told of the floor: which, and how deep. Never its seed or its plan.
func _stand(peer: int, ticket: InstanceTicket, at: Vector2, state: Dictionary) -> void:
	var delver: NetDelver = (load(DELVER_SCENE) as PackedScene).instantiate()
	delver.name = str(peer)
	delver.peer_id = peer
	delver.account_id = ticket.account_id
	delver.username = ticket.username
	delver.position = at
	if state.has("facing"):
		delver.facing = state["facing"]
		delver.torch_lit = state["torch"]
		delver.stamina_state = state["stamina"]
	_delvers_node.add_child(delver)
	_delvers[ticket.account_id] = delver
	(_glows[ticket.account_id] as SightLedger.Thing).light = delver.get_torch().get_light_source()
	(
		_feed
		. welcome
		. rpc_id(
			peer,
			{
				"peer": peer,
				"x": at.x,
				"y": at.y,
				"name": ticket.username,
				"floor": floor_number,
				"biome": _config.biome_name,
				"tile": _config.tile_size,
			}
		)
	)


## Takes [param account]'s delver off the floor for good, and tells whoever could see it.
func _remove(account: String) -> void:
	var delver: NetDelver = _delvers.get(account, null)
	if delver != null:
		delver.queue_free()
	var gone: Array[int] = []
	for things: Dictionary in [_bodies, _glows]:
		var thing: SightLedger.Thing = things.get(account, null)
		if thing != null:
			gone.append(thing.id)
	for map: Dictionary in [_delvers, _ledgers, _bodies, _glows, _parties]:
		map.erase(account)
	_roster.release(account)
	_reporter.report("gone", account)
	for other: String in _account_peer.keys():
		var news: SightLedger.News = SightLedger.News.new()
		for id in gone:
			(_ledgers[other] as SightLedger).forget(id, news)
		if not news.is_empty():
			_feed.send(_account_peer[other], news, NetworkTime.tick)


## The instance is over: the service is told, and it stops.
func _finish() -> void:
	_over = true
	Log.info("Instance", "%s is over" % instance_id)
	_reporter.report("ended")
	if _reporter.is_enabled():
		await _reporter.flush()
	get_tree().quit(0)


## Which party [param ticket]'s player comes in with: their own when they came alone.
static func _party_of(ticket: InstanceTicket) -> String:
	return ticket.party_id if not ticket.party_id.is_empty() else ticket.account_id


## Every network tick loop: after the delvers have moved, each connected player is told what they
## see.
func _on_ticks() -> void:
	_ticks += 1
	if _ticks % FEED_EVERY_TICKS != 0 or _account_peer.is_empty():
		return
	_looks += 1
	var remember: bool = _looks % REMEMBER_EVERY_LOOKS == 0
	_refresh_passing_things()
	_things.refresh_doors()
	var segments: PackedVector2Array = _visibility.get_segments()
	var version: int = _visibility.get_walls_version()
	var shared: Array[LightSource] = _visibility.get_lights()
	for account: String in _account_peer.keys():
		var delver: NetDelver = _delvers[account]
		# The floor's lamps and every torch, and of glows only the viewer's own.
		var lights: Array[LightSource] = shared.duplicate()
		lights.append(delver.glow)
		var news: SightLedger.News = (_ledgers[account] as SightLedger).look(
			delver.global_position,
			_profile,
			segments,
			lights,
			version,
			_ground,
			_things_for(account),
			remember
		)
		_feed.send(_account_peer[account], news, NetworkTime.tick)


## Everything [param account] could see, but themselves: held players stand where they dropped.
func _things_for(account: String) -> Array[SightLedger.Thing]:
	var things: Array[SightLedger.Thing] = _things.things.duplicate()
	for other: String in _bodies.keys():
		if other != account:
			things.append(_bodies[other])
			things.append(_glows[other])
	return things


## Where each player is and what they look like, for whoever sees them.
func _refresh_passing_things() -> void:
	for account: String in _delvers.keys():
		var delver: NetDelver = _delvers[account]
		var body: SightLedger.Thing = _bodies[account]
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
		(_glows[account] as SightLedger.Thing).state = {
			"x": torch.global_position.x,
			"y": torch.global_position.y,
			"r": torch.radius,
			"c": torch.colour,
			"e": torch.energy,
		}


## A player asks to open or shut a door. Done if they are in reach of a door they were shown;
## otherwise they are told why not.
func _on_door_asked(peer: int, door_id: int) -> void:
	var account: String = _peer_account.get(peer, "")
	var delver: NetDelver = _delvers.get(account, null)
	var door: Door = _things.doors.get(door_id, null)
	if delver == null:
		return
	# A door the player was never shown is, to them, no door at all.
	if door == null or not (_ledgers[account] as SightLedger).knows(door_id):
		return
	var reach: float = NetDelver.REACH + REACH_SLACK
	if door.interaction_point(delver.global_position).distance_to(delver.global_position) > reach:
		_feed.tell.rpc_id(peer, "Too far away.")
		return
	if door.closed and door.locked:
		_feed.tell.rpc_id(peer, door.refusal())
		return
	door.closed = not door.closed
