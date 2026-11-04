class_name InstanceServer
extends Node2D
## One instance, run by the game itself with no screen (decisions 0053, 0054 and 0055).
##
## It builds floors from a seed it never shares, lets in the players whose tickets it can check,
## and runs the game on them: their movement through Netfox, their fighting, the creatures, the
## doors and traps, the loot, the light and sight of every one of them. Each player is told what
## they can see, and nothing else. What each player brought, opened, picked up and carried out is
## reported to the service, which keeps every item and every roll ([InstanceService]); what
## happens to each player's seat is reported too ([InstanceReporter]).
##
## Parties come in at six entrances far apart, each at the free one farthest from the parties
## inside, during the instance's first minutes only ([InstanceRoster]). A player whose connection
## drops is held where they stood for ninety seconds, still in the dark and still in danger; a
## fresh ticket picks them up again. A player held too long, or who leaves, has abandoned their
## run, which is a death. A delver who goes down the stairs is moved to the next floor, built when
## the first comes down to it. Once its window has closed and nobody is in it or held, the
## instance ends itself.
##
## Started by the service's launcher, or from the command line, headless:
##   Godot --headless --path game res://src/scenes/net/instance_server.tscn -- \
##       --instance=<id> --seed=<number> [--floor=1] [--port=7777] [--window=240] [--lights=off]
## with the ticket secret in [constant SECRET_VARIABLE]. Without the secret it will not start.
## [code]--lights=off[/code] puts out the floor's own lamps, for tests that need the dark.
## [code]--test-hooks[/code] lets a test player be stood beside what it needs to reach, which the
## service's launcher passes only where its own settings allow it, never in production; with them,
## [code]--bots=<count>[/code] makes players of the server's own, for a load test
## ([InstanceBots]).

## The player's machine is told this many times a second at most what they can see.
const FEED_EVERY_TICKS: int = 2
## With more players than this connected, each is told every third tick instead: drawn four ticks
## behind, what moves still runs smooth on their screen, and a third less sight is worked out
## (decision 0059).
const FULL_RATE_UP_TO: int = 8
const FEED_EVERY_TICKS_BUSY: int = 3
## And what they see is taken into memory at least this often, in looks, though nothing moved:
## lights move with the players carrying them.
const REMEMBER_EVERY_LOOKS: int = 4

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 18
## Connections past the players, so a player whose old connection is not yet known to be dead can
## still reach the server on a new one and take their place (decision 0059).
const SPARE_CONNECTIONS: int = 6
const ENTRANCES: int = 6
## How long the instance takes new parties, in seconds, unless told otherwise.
const DEFAULT_WINDOW: float = 240.0
## Where the secret tickets are signed with comes from.
const SECRET_VARIABLE: String = "DESCENT_INSTANCE_SECRET"
## How long a player has to present a ticket after connecting, in seconds.
const AUTH_SECONDS: float = 5.0
## How far apart members of a party come in, about their entrance, in pixels.
const PARTY_SPACING: float = 72.0
## How often holds and the end are looked at, in seconds.
const CHECK_EVERY: float = 1.0

const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"
const VISION: String = "res://src/resources/vision/default_vision_profile.tres"
## Where the ids of the things players are start: past every floor's.
const DELVER_IDS: int = 100_000_000
## Up to this many players look on the main thread: for so few, waking threads costs more than
## it saves.
const LOOKS_ON_MAIN_THREAD: int = 3
## Physics steps a second on the server: as many as network ticks. Creatures think and move on
## each, and at sixty, as offline, eighteen players' floors spent most of each second on them
## (decision 0059).
const PHYSICS_TICKS: int = 30

var instance_id: String = ""
var run_seed: int = 0
var first_floor: int = 1
var port: int = DEFAULT_PORT
var lamps_lit: bool = true
var window_seconds: float = DEFAULT_WINDOW
## Whether a test player may ask to be stood beside what it needs to reach.
var test_hooks: bool = false
## How many bots to make, with the test hooks on.
var bot_count: int = 0

## Every player, by account: connected, or held after dropping, until their run is settled.
var players: Dictionary = {}
## Who is in which party, and the invitations between them (decision 0056).
var parties: InstanceParties = InstanceParties.new()
## Every blow between players and every leaving of a party, to judge a killing by.
var judge: KillJudge = KillJudge.new()
## How often each machine may ask for each thing; a machine that floods is let go (decision 0059).
var gate: RpcGate = RpcGate.new()

var _secret: PackedByteArray = PackedByteArray()
var _roster: InstanceRoster = null
var _eyes: VisionProfile = null
## Every floor built, by depth.
var _floors: Dictionary = {}
## Which account each connected peer is.
var _peer_account: Dictionary = {}
## Tickets checked, by peer, until that peer is in.
var _admitted: Dictionary = {}
var _next_delver_id: int = DELVER_IDS
var _ticks: int = 0
## Seconds since the instance opened.
var _clock: float = 0.0
var _since_check: float = 0.0
var _over: bool = false

@onready var feed: SightFeed = $Feed
@onready var talk: TalkFeed = $Talk
@onready var service: InstanceService = $Service
@onready var acts: InstanceActs = $Acts
@onready var chat: InstanceChat = $Chat
@onready var voice: VoiceFeed = $Voice
@onready var speech: InstanceVoice = $Speech
@onready var _load: InstanceLoad = $Load
@onready var _floors_node: Node2D = $World/Floors
@onready var _delvers_node: Node2D = $World/Delvers
@onready var _reporter: InstanceReporter = $Reporter


func _ready() -> void:
	Engine.physics_ticks_per_second = PHYSICS_TICKS
	_eyes = load(VISION) as VisionProfile
	acts.server = self
	var problem: String = _read_arguments()
	if problem.is_empty():
		_reporter.setup(instance_id)
		service.setup(instance_id)
		if floor_at(first_floor) == null:
			problem = "the first floor would not build"
	if problem.is_empty():
		problem = _listen()
	if not problem.is_empty():
		Log.error("Instance", problem)
		printerr("INSTANCE FAILED: %s" % problem)
		get_tree().quit(2)
		return
	feed.door_asked.connect(_on_use_asked)
	feed.use_asked.connect(_on_use_asked)
	feed.leave_asked.connect(_on_leave_asked)
	feed.arrange_asked.connect(_on_arrange_asked)
	feed.drop_asked.connect(_on_drop_asked)
	feed.drink_asked.connect(_on_drink_asked)
	chat.setup(self)
	($Invites as InstanceInvites).setup(self)
	speech.setup(self)
	if test_hooks:
		Log.warn("Instance", "started with test hooks: test players may be moved about")
		feed.warp_asked.connect(_on_warp_asked)
		if bot_count > 0:
			$Bots.setup(self, bot_count)
	NetworkTime.after_tick_loop.connect(_on_ticks)
	_load.setup(self)
	print("INSTANCE READY port=%d instance=%s" % [port, instance_id])


func _process(delta: float) -> void:
	_clock += delta
	_since_check += delta
	if _since_check < CHECK_EVERY or _over:
		return
	_since_check = 0.0
	# Held too long: they have walked away from their run, which is a death.
	for account in _roster.expired(_clock):
		var held: InstancePlayer = players.get(account, null)
		if held != null:
			acts.abandon(held)
	if _roster.is_over(_clock, _peer_account.size()) and players.is_empty():
		_finish()


## The floor at [param depth], built when somebody first needs it. Null if it would not build.
func floor_at(depth: int) -> InstanceFloor:
	if _floors.has(depth):
		return _floors[depth]
	var built: InstanceFloor = InstanceFloor.new()
	_floors_node.add_child(built)
	var problem: String = built.build(run_seed, depth, _free_slot(), lamps_lit, ENTRANCES)
	if not problem.is_empty():
		Log.error("Instance", problem)
		built.queue_free()
		return null
	_floors[depth] = built
	if _roster == null:
		# The first floor is where parties come in.
		_roster = InstanceRoster.new(built.plan, built.entrance_rooms, 0.0)
		_roster.window_seconds = window_seconds
	Log.info("Instance", "%s floor %d: %s" % [instance_id, depth, built.plan.describe()])
	acts.declare(built)
	return built


## Stands [param player] on floor [param depth] at its first entrance, come down the stairs: their
## delver moved, what they had been shown of the floor above forgotten.
func move_to_floor(player: InstancePlayer, depth: int) -> void:
	var below: InstanceFloor = floor_at(depth)
	if below == null or player.delver == null:
		return
	var state: Dictionary = _state_of(player.delver)
	_leave_floor(player)
	_take_delver(player)
	player.floor = below
	player.ledger = SightLedger.new()
	var at: Vector2 = below.entrances[0] if not below.entrances.is_empty() else below.offset()
	_stand(player, at, state, true)


## Seconds since the instance opened: the clock blows and leavings are judged by.
func clock() -> float:
	return _clock


## Takes [param player] out of the instance for good, once their run is settled: their delver
## goes, and so does every trace of them in what others see.
func let_go(player: InstancePlayer) -> void:
	_leave_floor(player)
	_take_delver(player)
	players.erase(player.account)
	parties.remove(player.account)
	chat.forget(player)
	speech.forget(player)
	_roster.release(player.account)
	_reporter.report("gone", player.account)
	_forget_for_everyone(player)
	if player.is_connected_now():
		_peer_account.erase(player.peer)
		(multiplayer as SceneMultiplayer).disconnect_peer(player.peer)
		player.peer = 0


## Takes [param player]'s fallen delver out of what anybody sees, leaving the player: a death,
## whose body others see as the remains it left. The delver itself stands on, still, unseen, until
## the player goes, so the input their machine still sends has somewhere to go.
func fell_from_floor(player: InstancePlayer) -> void:
	_leave_floor(player)
	_forget_for_everyone(player)


## Whether the machine [param peer] may ask for [param kind] now. A machine refused too often is
## flooding, and its connection is let go: its player is held, as for any dropped connection.
func admit(peer: int, kind: StringName) -> bool:
	if gate.allow(peer, kind, _clock):
		return true
	if gate.is_flooding(peer) and _peer_account.has(peer):
		var player: InstancePlayer = player_of(peer)
		Log.warn(
			"Instance",
			"%s flooded the server, and was let go" % (player.username if player else str(peer))
		)
		# Held, as for any dropped connection, before the connection goes.
		_on_peer_disconnected(peer)
		_cut(peer)
	return false


## Lets the connection [param peer] go at once: what it still sends is dropped unread, rather than
## each piece of it arriving for a peer no longer known. Whoever it was is already held or gone.
func _cut(peer: int) -> void:
	var enet: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var line: ENetPacketPeer = enet.get_peer(peer) if enet != null else null
	(multiplayer as SceneMultiplayer).disconnect_peer(peer)
	if line != null and line.is_active():
		line.peer_disconnect_now()


## Tells [param player] something, if they are there to read it.
func tell(player: InstancePlayer, text: String) -> void:
	if player.is_connected_now():
		feed.tell.rpc_id(player.peer, text)


## Tells [param player] what they carry now, and gives their delver what it does.
func repack(player: InstancePlayer) -> void:
	if player.delver != null:
		player.delver.equip(player.pack.effects())
	if player.is_connected_now():
		feed.pack.rpc_id(player.peer, player.pack.snapshot())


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
			first_floor = maxi(1, value.to_int())
		elif argument.begins_with("--port="):
			port = clampi(value.to_int(), 1024, 65535)
		elif argument.begins_with("--window="):
			window_seconds = clampf(value.to_float(), 5.0, 3600.0)
		elif argument == "--lights=off":
			lamps_lit = false
		elif argument == "--test-hooks":
			test_hooks = true
		elif argument.begins_with("--bots="):
			bot_count = clampi(value.to_int(), 0, MAX_PLAYERS)
	_secret = OS.get_environment(SECRET_VARIABLE).to_utf8_buffer()
	if instance_id.is_empty():
		return "no --instance given"
	if _secret.size() < InstanceTicket.MIN_SECRET_BYTES:
		return (
			"%s is missing or shorter than %d bytes"
			% [SECRET_VARIABLE, InstanceTicket.MIN_SECRET_BYTES]
		)
	return ""


func _free_slot() -> int:
	var used: Dictionary = {}
	for built: InstanceFloor in _floors.values():
		used[built.slot] = true
	var slot: int = 0
	while used.has(slot):
		slot += 1
	return slot


## Opens the instance to players. What went wrong, or nothing.
func _listen() -> String:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	var error: int = peer.create_server(port, MAX_PLAYERS + SPARE_CONNECTIONS)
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
	InstanceLink.keep_unreliable(api.multiplayer_peer, peer)
	var checked: InstanceTicket.Checked = InstanceTicket.check(
		data.get_string_from_utf8(), _secret, instance_id, int(Time.get_unix_time_from_system())
	)
	var refusal: String = checked.refusal
	if checked.is_ok():
		var ticket: InstanceTicket = checked.ticket
		var known: InstancePlayer = players.get(ticket.account_id, null)
		if known != null and known.is_connected_now() and _may_be_taken_over(known):
			_displace(known)
		if known != null and (known.is_connected_now() or known.ended):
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


## Whether a fresh ticket may take [param player]'s place from their old connection: standing,
## and doing nothing that must finish first.
static func _may_be_taken_over(player: InstancePlayer) -> bool:
	return player.delver != null and not player.ended and not player.falling and not player.busy


## A fresh ticket for a player still connected: their old connection is surely dead, as when the
## game was started again after a crash, before anything here noticed. It is let go and its player
## held, as for any drop, for the new connection to pick up at once.
func _displace(player: InstancePlayer) -> void:
	var old: int = player.peer
	Log.info("Instance", "%s is back on a new connection; the old one is let go" % player.username)
	_on_peer_disconnected(old)
	_cut(old)


func _on_peer_connected(peer: int) -> void:
	var ticket: InstanceTicket = _admitted.get(peer, null)
	_admitted.erase(peer)
	if ticket == null:
		(multiplayer as SceneMultiplayer).disconnect_peer(peer)
		return
	_peer_account[peer] = ticket.account_id
	var held: InstancePlayer = players.get(ticket.account_id, null)
	if held != null and _roster.is_held(ticket.account_id):
		_rejoin(peer, held)
	else:
		_arrive(peer, ticket)


## Their connection lost, a player is held where they stood: their delver stays, unable to act,
## and others go on seeing it, and so do the creatures.
func _on_peer_disconnected(peer: int) -> void:
	_admitted.erase(peer)
	gate.forget(peer)
	var account: String = _peer_account.get(peer, "")
	if account.is_empty():
		return
	_peer_account.erase(peer)
	var player: InstancePlayer = players.get(account, null)
	if player == null:
		return
	player.peer = 0
	if player.ended:
		# Settled already: nothing to hold them for.
		let_go(player)
		return
	if player.falling:
		# Fallen: their run is being settled, and they are let go once it is.
		return
	if player.delver == null:
		# Gone before they ever stood: their run never began here.
		players.erase(account)
		return
	_roster.hold(account, player.party, {}, _clock)
	_hold(player)
	_reporter.report("dropped", account)
	Log.info("Instance", "%s dropped, held" % player.username)


## A player leaves on purpose: they have walked away from their run, which is a death; or their
## run is over already, and they are let go.
func _on_leave_asked(peer: int) -> void:
	var player: InstancePlayer = player_of(peer)
	if player == null or not admit(peer, &"leave"):
		return
	if player.ended:
		let_go(player)
	else:
		acts.abandon(player)


## A player new to the instance: what they brought is asked of the service first, and they come
## in at their party's entrance once it answers.
func _arrive(peer: int, ticket: InstanceTicket) -> void:
	var player: InstancePlayer = InstancePlayer.new(ticket)
	player.peer = peer
	player.busy = true
	players[player.account] = player
	var pack: DelverPack = await acts.pack_for(player)
	player.busy = false
	if players.get(player.account) != player or not player.is_connected_now():
		if players.get(player.account) == player:
			players.erase(player.account)
		return
	if pack == null:
		feed.tell.rpc_id(peer, "The vault knows of no run of yours here.")
		players.erase(player.account)
		_peer_account.erase(peer)
		(multiplayer as SceneMultiplayer).disconnect_peer(peer)
		return
	player.pack = pack
	parties.join(player.account, player.party)
	var place: Vector2i = _roster.arrive(player.party)
	player.floor = floor_at(first_floor)
	var gates: PackedVector2Array = player.floor.entrances
	var at: Vector2 = gates[clampi(place.x, 0, gates.size() - 1)]
	if place.y > 0:
		at += Vector2.from_angle(TAU * float(place.y - 1) / 6.0) * PARTY_SPACING
	player.body = SightLedger.Thing.new(_next_delver_id, SightLedger.DELVER)
	player.glow = SightLedger.Thing.new(_next_delver_id + 1, SightLedger.GLOW)
	_next_delver_id += 2
	_stand(player, at, {})
	_reporter.report("joined", player.account)
	Log.info("Instance", "%s came in at entrance %d" % [player.username, place.x])


## Makes bot [param index] (see [InstanceBots]): in by its party's entrance as a player would be,
## with what a run is issued.
func add_bot(index: int) -> InstancePlayer:
	var player: InstancePlayer = InstancePlayer.new()
	player.account = "bot-%d" % index
	player.username = "Bot%d" % index
	player.party = "bots-%d" % (index / 3)
	player.bot = true
	player.pack = DelverPack.new()
	player.pack.issue(true)
	players[player.account] = player
	parties.join(player.account, player.party)
	var place: Vector2i = _roster.arrive(player.party)
	player.floor = floor_at(first_floor)
	var at: Vector2 = player.floor.entrances[clampi(place.x, 0, player.floor.entrances.size() - 1)]
	if place.y > 0:
		at += Vector2.from_angle(TAU * float(place.y - 1) / 6.0) * PARTY_SPACING
	player.body = SightLedger.Thing.new(_next_delver_id, SightLedger.DELVER)
	player.glow = SightLedger.Thing.new(_next_delver_id + 1, SightLedger.GLOW)
	_next_delver_id += 2
	_stand(player, at, {})
	return player


## A held player comes back: a new delver stands where the old one was held, as it was, and they
## are shown again everything they had seen.
func _rejoin(peer: int, player: InstancePlayer) -> void:
	_roster.take_back(player.account)
	player.peer = peer
	var held: NetDelver = player.delver
	var at: Vector2 = held.global_position if held != null else player.floor.entrances[0]
	var state: Dictionary = _state_of(held) if held != null else {}
	_leave_floor(player)
	_take_delver(player)
	# The same memory, shown again from the beginning: the player's machine starts with nothing.
	var fresh: SightLedger = SightLedger.new()
	fresh.explored = player.ledger.explored
	player.ledger = fresh
	_stand(player, at, state)
	_reporter.report("rejoined", player.account)
	Log.info("Instance", "%s came back" % player.username)


## A player whose connection dropped stands where they were, still: a delver no input reaches,
## rather than one going on as its last input said.
func _hold(player: InstancePlayer) -> void:
	var held: NetDelver = player.delver
	var state: Dictionary = _state_of(held)
	var at: Vector2 = held.global_position
	_leave_floor(player)
	_take_delver(player)
	_stand(player, at, state)


## What a delver was doing, to stand another as it was.
static func _state_of(delver: NetDelver) -> Dictionary:
	return {
		"facing": delver.facing,
		"stamina": delver.stamina_state,
		"mana": delver.mana_state,
		"torch": delver.torch_lit,
		"health": delver.get_combatant().get_health().get_current(),
	}


## Stands a delver for [param player] at [param at] on their floor, as [param state] says, and
## tells them where they are, what they carry and how hurt they are; [param below] when they came
## down the stairs to it.
func _stand(player: InstancePlayer, at: Vector2, state: Dictionary, below: bool = false) -> void:
	var delver: NetDelver = (load(DELVER_SCENE) as PackedScene).instantiate()
	delver.name = str(player.peer) if player.peer != 0 else "Held%d" % player.body.id
	# Held, nobody steers it but the server, which asks nothing of it.
	delver.peer_id = player.peer if player.peer != 0 else multiplayer.get_unique_id()
	delver.account_id = player.account
	delver.username = player.username
	delver.position = at
	# Before it is in the tree, so its health and stamina are made at the class's size.
	ClassEffects.apply_to_net_delver(delver, player.pack.class_definition())
	delver.body = CharacterModels.body_of(player.pack.class_id)
	delver.look = player.pack.look
	delver.equip(player.pack.effects())
	var input: DelverInput = delver.get_node("Input") as DelverInput
	input.scripted = player.peer == 0
	if state.has("facing"):
		delver.facing = state["facing"]
		delver.torch_lit = state["torch"]
		delver.stamina_state = state["stamina"]
		delver.mana_state = state.get("mana", delver.mana_state)
		input.torch_on = state["torch"]
	# The floor it stands on is the one it sees by and is heard on.
	delver.set_meta(VisibilityController.SCOPE, player.floor.visibility)
	delver.set_meta(NoiseBus.SCOPE, player.floor.bus)
	_delvers_node.add_child(delver)
	if state.has("health"):
		var health: HealthPool = delver.get_combatant().get_health()
		var lost: float = health.get_capacity() - float(state["health"])
		if lost > 0.0:
			health.apply(DamagePacket.new(lost, DamageType.Kind.SLASH), null)
	delver.fell.connect(acts.fall.bind(player))
	delver.moved_by.connect(_on_moved_by.bind(player))
	delver.struck.connect(_on_struck.bind(player))
	# Its bow's arrows come out of the bag the server keeps, and fall on the floor it stands on.
	delver.spend_ammo = acts.spend_arrow.bind(player)
	delver.arrow_stopped.connect(acts.arrow_fell.bind(player, player.floor))
	player.delver = delver
	player.told_vitals = {}
	player.floor.delvers.append(delver)
	player.floor.set_running(true)
	player.glow.light = delver.get_torch().get_light_source()
	if not player.is_connected_now():
		return
	if below:
		feed.change_floor.rpc_id(player.peer, _facts_of(player))
	else:
		feed.welcome.rpc_id(player.peer, _facts_of(player))
		chat.welcome(player)
	feed.pack.rpc_id(player.peer, player.pack.snapshot())


## What a player is told of who and where they are: which floor and how deep. Never its seed or
## its plan.
func _facts_of(player: InstancePlayer) -> Dictionary:
	return {
		"peer": player.peer,
		"x": player.delver.global_position.x,
		"y": player.delver.global_position.y,
		"name": player.username,
		"floor": player.floor.depth,
		"biome": player.floor.config.biome_name,
		"tile": player.floor.config.tile_size,
		# Its machine moves and breathes its own delver ahead of the server's word, by the class's
		# numbers as the server has them.
		"class": String(player.pack.class_id),
		"look": player.pack.look.to_dictionary(),
	}


func _take_delver(player: InstancePlayer) -> void:
	if player.delver == null:
		return
	# Gone at once, not at the frame's end: a new one takes its name in the same frame, and
	# whatever still holds the old one, a signal under way or a message on its way, finds it gone
	# rather than reaching a delver outside the floor.
	if player.delver.get_parent() != null:
		player.delver.get_parent().remove_child(player.delver)
	player.delver.free()
	player.delver = null


func _leave_floor(player: InstancePlayer) -> void:
	if player.floor == null or player.delver == null:
		return
	player.floor.delvers.erase(player.delver)
	if player.floor.delvers.is_empty() and not _anyone_on(player.floor):
		player.floor.set_running(false)


## Whether anybody still stands on [param here], alive or held.
func _anyone_on(here: InstanceFloor) -> bool:
	for other: InstancePlayer in players.values():
		if other.floor == here and other.delver != null and not other.ended:
			if here.delvers.has(other.delver):
				return true
	return false


## Whoever had been shown [param player] is told they are gone.
func _forget_for_everyone(player: InstancePlayer) -> void:
	var gone: Array[int] = []
	for thing: SightLedger.Thing in [player.body, player.glow]:
		if thing != null:
			gone.append(thing.id)
	for other: InstancePlayer in players.values():
		if other == player or not other.is_connected_now():
			continue
		var news: SightLedger.News = SightLedger.News.new()
		for id in gone:
			other.ledger.forget(id, news)
		if not news.is_empty():
			feed.send(other.peer, news, NetworkTime.tick)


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


func player_of(peer: int) -> InstancePlayer:
	return players.get(_peer_account.get(peer, ""), null)


## Every network tick loop: after the delvers have moved, what they did is landed, and each
## connected player is told what they see.
func _on_ticks() -> void:
	var delta: float = NetworkTime.ticktime
	for player: InstancePlayer in players.values():
		if player.delver != null:
			player.delver.after_ticks(delta)
	_ticks += 1
	if _peer_account.is_empty():
		return
	# Each player looks on their own tick of every few, so the looks of a full instance are spread
	# over the ticks between rather than all taken on one.
	var every: int = FEED_EVERY_TICKS
	if _peer_account.size() > FULL_RATE_UP_TO:
		every = FEED_EVERY_TICKS_BUSY
	var due: Array[InstancePlayer] = []
	for player: InstancePlayer in players.values():
		if (player.is_connected_now() or player.bot) and player.delver != null:
			if (_ticks + player.body.id / 2) % every == 0:
				due.append(player)
	if due.is_empty():
		return
	var began: int = Time.get_ticks_usec()
	_refresh_players()
	for built: InstanceFloor in _floors.values():
		if not built.delvers.is_empty():
			built.watch_bolts()
			built.things.refresh()
	var refreshed: int = Time.get_ticks_usec()
	var lookers: Array[InstancePlayer] = due
	for player in lookers:
		player.looks_taken += 1
		player.sight = _sight_of(player, player.looks_taken % REMEMBER_EVERY_LOOKS == 0)
	var gathered: int = Time.get_ticks_usec()
	# Each player's look is theirs alone: taken all at once, on every core there is, and what each
	# found told here, once all are done (decision 0059).
	if lookers.size() <= LOOKS_ON_MAIN_THREAD:
		for index in lookers.size():
			_look(index, lookers)
	else:
		var task: int = WorkerThreadPool.add_group_task(
			_look.bind(lookers), lookers.size(), -1, true, "looks"
		)
		WorkerThreadPool.wait_for_group_task_completion(task)
	var looked: int = Time.get_ticks_usec()
	for player in lookers:
		player.sight = null
		if player.bot:
			continue
		feed.send(player.peer, player.news, NetworkTime.tick)
		_tell_vitals(player)
		_tell_party(player)
	var parts: Dictionary = {
		&"refresh": refreshed - began,
		&"gather": gathered - refreshed,
		&"looks": looked - gathered,
		&"tell": Time.get_ticks_usec() - looked,
	}
	_load.note_look(parts)
	parties.expire(_clock)


## What [param player] looks with now, from where their delver stands: gathered here, on the main
## thread, from the floor and the delver, so the look can be taken on another.
func _sight_of(player: InstancePlayer, remember: bool) -> SightLedger.Glance:
	var seen_from: InstanceFloor = player.floor
	var sight: SightLedger.Glance = SightLedger.Glance.new()
	sight.origin = player.delver.global_position
	sight.profile = _vision_of(player)
	sight.segments = seen_from.visibility.get_segments()
	# The floor's lamps and every torch, and of glows only the viewer's own.
	sight.lights = seen_from.visibility.get_lights().duplicate()
	sight.lights.append(player.delver.glow)
	sight.walls_version = seen_from.visibility.get_walls_version()
	sight.ground = seen_from.ground
	sight.things = _things_for(player)
	sight.remember = remember
	return sight


## Takes the look of the player at [param index] of [param lookers], on whatever thread runs it.
func _look(index: int, lookers: Array[InstancePlayer]) -> void:
	var player: InstancePlayer = lookers[index]
	player.news = player.ledger.look_with(player.sight)


## How [param player] sees: the game's own eyes, and what any organ in them makes of those.
func _vision_of(player: InstancePlayer) -> VisionProfile:
	if player.pack == null or player.pack.organ == null:
		return _eyes
	var organ: OrganItem = player.pack.organ.definition as OrganItem
	return _eyes if organ == null else OrganEffects.compose(_eyes, organ)


## Everything [param player] could see on their floor, but themselves.
func _things_for(player: InstancePlayer) -> Array[SightLedger.Thing]:
	var things: Array[SightLedger.Thing] = player.floor.things.things.duplicate()
	for other: InstancePlayer in players.values():
		if other == player or other.ended or other.floor != player.floor:
			continue
		if other.delver != null:
			things.append(other.body)
			things.append(other.glow)
	return things


## Where each player is and what they look like, for whoever sees them.
func _refresh_players() -> void:
	for player: InstancePlayer in players.values():
		var delver: NetDelver = player.delver
		if delver == null or player.ended:
			continue
		player.body.points = delver.sight_points()
		player.body.state = {
			"x": delver.global_position.x,
			"y": delver.global_position.y,
			"vx": delver.velocity.x,
			"vy": delver.velocity.y,
			"f": int(delver.facing),
			"t": delver.torch_lit,
			"name": delver.username,
			"p": String(delver.pose()),
			"sw": delver.swing_timing,
			"g": delver.is_guarding(),
			"w": _id_of(delver.weapon),
			"s": _id_of(delver.shield),
			"l": _id_of(delver.light_item),
			"rs": player.skulls.x,
			"ps": player.skulls.y,
			# Its class's body and its colours, as others see it (decision 0072).
			"cls": String(player.pack.class_id),
			"lk": player.pack.look.to_dictionary(),
			"at": delver.action_timing,
		}
		var torch: Torch = delver.get_torch()
		player.glow.state = {
			"x": torch.global_position.x,
			"y": torch.global_position.y,
			"r": torch.radius,
			"c": torch.colour,
			"e": torch.energy,
		}


static func _id_of(definition: ItemDefinition) -> String:
	return "" if definition == null else String(definition.id)


## Tells [param player] how hurt they are, when it has changed.
func _tell_vitals(player: InstancePlayer) -> void:
	var combat: Combatant = player.delver.get_combatant()
	var health: HealthPool = combat.get_health()
	var vitals: Dictionary = {
		"hp": snappedf(health.get_current(), 0.1),
		"max": health.get_capacity(),
		"poisoned": combat.get_poison().is_poisoned(),
		"burning": combat.get_burning().is_poisoned(),
		"dead": player.delver.dead,
	}
	if vitals != player.told_vitals:
		player.told_vitals = vitals
		feed.vitals.rpc_id(player.peer, vitals)


## Tells [param player] how their party stands, when it has changed: each other member's name,
## skulls and health, and whether they are in, held or down. Never where they are.
func _tell_party(player: InstancePlayer) -> void:
	var shown: Array = []
	for account in parties.members(parties.party_of(player.account)):
		var other: InstancePlayer = players.get(account, null)
		if other == null or other == player:
			continue
		var health: float = 0.0
		if other.delver != null:
			health = other.delver.get_combatant().get_health().get_ratio()
		var state: String = "in"
		if other.ended or other.falling or other.delver == null or other.delver.dead:
			state = "down"
		elif not other.is_connected_now():
			state = "held"
		(
			shown
			. append(
				{
					"name": other.username,
					"rs": other.skulls.x,
					"ps": other.skulls.y,
					"hp": snappedf(health, 0.01),
					"state": state,
				}
			)
		)
	if shown != player.told_party:
		player.told_party = shown
		talk.show_party.rpc_id(player.peer, shown)


## Something the server decided moved a player's delver: their machine is told, to move it the same.
func _on_moved_by(tick: int, kind: StringName, amount: float, player: InstancePlayer) -> void:
	if player.is_connected_now():
		feed.effect.rpc_id(player.peer, tick, kind, amount)


func _on_use_asked(peer: int, thing_id: int) -> void:
	var player: InstancePlayer = player_of(peer)
	if player != null and admit(peer, &"use") and player.can_act():
		acts.use(player, thing_id)


func _on_arrange_asked(peer: int, proposal: Dictionary) -> void:
	var player: InstancePlayer = player_of(peer)
	if player != null and admit(peer, &"arrange") and player.can_act():
		acts.arrange(player, proposal)


func _on_drop_asked(peer: int, item_id: String) -> void:
	var player: InstancePlayer = player_of(peer)
	if player != null and admit(peer, &"drop") and player.can_act():
		acts.drop(player, item_id)


func _on_drink_asked(peer: int, kind: String) -> void:
	var player: InstancePlayer = player_of(peer)
	if player == null or not admit(peer, &"drink") or not player.can_act():
		return
	if kind.is_empty():
		acts.drink(player)
	else:
		acts.drink_kind(player, StringName(kind))


## A player was struck: by whom is noted, for whether a killing was provoked.
func _on_struck(source: String, player: InstancePlayer) -> void:
	if source.begins_with("player:"):
		judge.struck(player.account, source.trim_prefix("player:"), _clock)


## For tests only: stands a test player's delver beside the nearest thing of [param kind] on their
## floor that is there to be used, as if they had walked to it; or, for [code]player:<name>[/code],
## beside that player, so two test players meet wherever the floor put them; or, for
## [code]wound:<health>[/code], leaves their delver that much health, as if hurt on the way, so
## one blow can end it.
func _on_warp_asked(peer: int, kind: String) -> void:
	var player: InstancePlayer = player_of(peer)
	if player == null or not admit(peer, &"warp") or not player.can_act() or not test_hooks:
		return
	if kind.begins_with("wound:"):
		var health: HealthPool = player.delver.get_combatant().get_health()
		var lost: float = health.get_current() - maxf(1.0, kind.trim_prefix("wound:").to_float())
		if lost > 0.0:
			health.apply(DamagePacket.new(lost, DamageType.Kind.SLASH), null)
		return
	var from: Vector2 = player.delver.global_position
	var best: Vector2 = Vector2.INF
	if kind.begins_with("player:"):
		best = _player_at(player, kind.trim_prefix("player:"))
		kind = ""
	# A body is a creature that is dead; a creature asked for is one alive.
	var wants_dead: bool = kind == "body"
	var named: String = "creature" if wants_dead else kind
	for thing: SightLedger.Thing in player.floor.things.things:
		if String(thing.kind) != named or thing.state.get("gone", false):
			continue
		if bool(thing.state.get("dead", false)) != wants_dead:
			continue
		var at: Vector2 = Vector2(
			float(thing.state.get("x", 0.0)), float(thing.state.get("y", 0.0))
		)
		if best == Vector2.INF or at.distance_to(from) < best.distance_to(from):
			best = at
	if best == Vector2.INF:
		return
	var beside: Vector2 = player.floor.scatter(best + Vector2(0.0, 56.0), 1)[0]
	_warp(player, beside)


## Where the player called [param name] stands on [param player]'s floor, or nowhere.
func _player_at(player: InstancePlayer, name: String) -> Vector2:
	for other: InstancePlayer in players.values():
		if other != player and other.username == name and other.delver != null:
			if other.floor == player.floor:
				return other.delver.global_position
	return Vector2.INF


## Stands [param player]'s delver at [param beside] on their floor, as if they had walked there.
func _warp(player: InstancePlayer, beside: Vector2) -> void:
	var state: Dictionary = _state_of(player.delver)
	_leave_floor(player)
	_take_delver(player)
	player.ledger = SightLedger.new()
	_stand(player, beside, state, true)
