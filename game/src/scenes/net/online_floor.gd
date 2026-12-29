class_name OnlineFloor
extends Node2D
## A floor played online, on a player's machine (decisions 0053 and 0055).
##
## Joins an instance server with a ticket, and from then on shows the player what the server says
## they can see and nothing else: the ground a tile at a time as it is first seen ([KnownStone]),
## and the doors, lamps, furniture, loot, creatures and other players in sight ([SeenThings]). The
## player's own delver ([NetDelver]) is steered at once and corrected by the server, swinging,
## guarding and dodging with it. The darkness on screen is worked out from what the machine knows,
## by the same rules as offline, and the 3D view draws it all as it draws a floor offline.
##
## What the player carries is the server's: this machine keeps a copy to show in the pack, which
## the pack screen arranges as offline, and asks the server to take the arrangement when the pack
## shuts ([DelverPack]). Using anything, searching, picking up, going through the gate or down the
## stairs, is asked of the server, which decides. When the run ends, through the gate or in the
## dark, the player is told what it came to and goes back to the camp.
##
## Players talk through the server (decision 0057): Enter opens a line, said to whoever is near
## enough to hear it or, begun with "/p ", to the party; what reaches the player is listed at the
## bottom left, and over the head of a speaker they can see. A right-click on a player offers to
## invite, mute, block or report them ([PlayerMenu]). Holding the voice key, V, speaks aloud to
## whoever is near enough to hear (decision 0058): a voice from a speaker in sight comes from them,
## with a mark beside their name, and one from the dark from nowhere in particular.
##
## A new player is taught each core rule the first time it matters ([HintWatch], decision 0060),
## from what the server shows and nothing else, so a hint can know no more than the player does.
##
## Joined through matchmaking ([method Online.play]), or from the command line, with
## [code]--join=host:port --ticket=...[/code] (or [code]DESCENT_JOIN[/code] and
## [code]DESCENT_TICKET[/code]).

const SCENE: String = "res://src/scenes/net/online_floor.tscn"
const DELVER_SCENE: String = "res://src/scenes/net/net_delver.tscn"

## How long a lost connection is tried again, and how often, finding the way back to the delver
## the server holds: a little less than it holds it.
const REJOIN_TRYING_MS: int = 80_000
const REJOIN_EVERY: float = 3.0
## How long the end of a run stays on screen before the camp, in seconds; longer after the first
## death, while what a death costs is told (decision 0060).
const END_SECONDS: float = 4.0
const DEATH_LESSON_SECONDS: float = 6.0

## In a development build, pictures are kept this often, in seconds, when asked for.
const CAPTURE_EVERY: float = 1.5

## Where to join, set by whatever sends the game here: {"host", "port", "ticket"}.
static var pending: Dictionary = {}

var _delver: NetDelver = null
var _view: WorldView = null
## What the floor sounds like, from what the player is shown (decision 0067).
var _audio: OnlineAudio = null
## The pack as this machine shows it, over the copy of what is carried.
var _equipment: Equipment = null
## What the server said is carried while the pack was open, to be shown once it shuts.
var _pending_pack: Dictionary = {}
var _depth: int = 1

## Where a development run keeps its pictures, and when the next is due.
var _capture_dir: String = ""
var _capture_left: float = 0.0
var _captured: int = 0
## Whether the player is leaving on purpose, so a lost connection is not a drop to come back from.
var _leaving: bool = false
## Whether the run is over, and the player on their way out.
var _ended: bool = false
var _interact_key: String = ""
## The development run's scripted player, while one plays.
var _scripted: ScriptedPlayer = null
## What notices the moment each first lesson matters (decision 0060), from what the server shows.
var _hints: HintWatch = null
## When the floor was arrived on, for how long it took (decision 0063).
var _arrived_msec: int = 0

@onready var _visibility: VisibilityController = $World/Visibility
@onready var _stone: KnownStone = $World/Stone
@onready var _things: SeenThings = $World/Things
@onready var _delvers: Node2D = $World/Delvers
@onready var _feed: SightFeed = $Feed
@onready var _talk: TalkFeed = $Talk
@onready var _voice: VoiceFeed = $Voice
@onready var _mic: VoiceMic = $Mic
@onready var _speakers: VoiceSpeakers = $Speakers
@onready var _link: InstanceLink = $Link
@onready var _status: PixelLabel = %Status
@onready var _hud: RunHud = %RunHud
@onready var _pack: InventoryScreen = %InventoryScreen
@onready var _menu: RunMenu = $RunMenuLayer/RunMenu
@onready var _party: PartyHud = %PartyHud
@onready var _nameplates: Nameplates = %Nameplates
@onready var _chat: ChatBox = %ChatBox
@onready var _players: PlayerMenu = %PlayerMenu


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
	# What is carried, as this machine is shown it; the pack borrows it, as offline.
	RunState.carried = CarriedLoadout.new()
	_interact_key = RunHud.key_label(&"interact")
	_feed.welcomed.connect(_on_welcomed)
	_feed.ground_shown.connect(_stone.learn)
	_feed.things_appeared.connect(_things.appear)
	_feed.things_changed.connect(_things.change)
	_feed.things_moved.connect(_things.move)
	_feed.things_vanished.connect(_things.vanish)
	_feed.told.connect(_hud.show_message)
	_feed.told.connect(_pack.show_message)
	_feed.packed.connect(_on_packed)
	_feed.vitals_shown.connect(_on_vitals)
	_feed.effect_taken.connect(_on_effect)
	_feed.run_ended.connect(_on_run_ended)
	_feed.floor_changed.connect(_on_floor_changed)
	_stone.piece_built.connect(_on_piece_built)
	_link.refused.connect(_on_refused)
	_link.lost.connect(_on_lost)
	_pack.toggled.connect(_on_pack_toggled)
	_pack.item_dropped.connect(_on_item_dropped)
	_pack.use_requested.connect(_on_use_requested)
	_menu.toggled.connect(func(_open: bool) -> void: _steer_if_free())
	_menu.abandon_confirmed.connect(leave)
	# The party: who is in it and how they are, invitations, and inviting (decision 0056); and what
	# is said, and what a player may do about another (decision 0057).
	_players.things = _things
	_nameplates.things = _things
	_talk.invited.connect(_party.show_invitation)
	_talk.party_shown.connect(_party.show_party)
	_talk.heard.connect(_on_heard)
	_talk.words_given.connect(_chat.take_words)
	_players.chosen.connect(_on_player_chosen)
	_chat.spoke.connect(
		func(text: String, party: bool) -> void:
			_talk.say.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, text, party)
	)
	_chat.line_chosen.connect(
		func(action: String, line_id: int) -> void:
			_talk.act.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, action, 0, line_id)
	)
	_chat.toggled.connect(func(_open: bool) -> void: _steer_if_free())
	_chat.toggled.connect(func(_open: bool) -> void: _mic.stop())
	_speakers.things = _things
	_voice.relayed.connect(_speakers.hear)
	_mic.frame_ready.connect(
		func(frame: int, packet: PackedByteArray) -> void:
			_voice.speak.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, frame, packet)
	)
	_mic.toggled.connect(_chat.show_speaking)
	_party.answered.connect(
		func(number: int, accepted: bool) -> void:
			_talk.answer_invite.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, number, accepted)
	)
	_party.leave_chosen.connect(
		func() -> void: _talk.leave_party.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
	)
	_watch_for_lessons()
	if target.is_empty():
		_status.text = "No instance to join."
		return
	_status.text = "Entering the dark..."
	var error: int = _link.join(str(target["host"]), int(target["port"]), str(target["ticket"]))
	if error != OK:
		_on_refused(error_string(error))


## Watches for the moment each first lesson matters, and tells it once (decision 0060). Online the
## moments come from what the instance server shows, which is only what the player can see, and
## from the use key's prompt, which only names what it showed.
func _watch_for_lessons() -> void:
	_hints = HintWatch.new()
	_hints.name = "Hints"
	_hints.hud = _hud
	_hints.target_of = func() -> Node: return _target() if _may_use() else null
	_hints.covered = func() -> bool: return _pack.is_open() or _menu.is_open() or _chat.is_open()
	_hints.typing = _chat.is_open
	add_child(_hints)
	_feed.things_appeared.connect(_hints.notice_shown)


## The spell chosen from the focus in hand and its price, or the seconds before it is ready; or
## nothing with no focus. As the offline hud says it.
func _spell_shown() -> String:
	var actions: DelverActions = _delver.get_node_or_null("Actions") as DelverActions
	var focus: FocusItem = _delver.effects.weapon as FocusItem
	if focus == null or focus.spells.is_empty() or actions == null:
		return ""
	var chosen: int = posmod(_delver.get_input().spell, focus.spells.size())
	var spell: SpellDefinition = focus.spell_at(chosen)
	if actions.cooldown_ticks > 0 and actions.cooldown_spell == chosen:
		return (
			"%s  %ds" % [spell.display_name, ceili(actions.cooldown_ticks * NetworkTime.ticktime)]
		)
	return "%s  %d" % [spell.display_name, roundi(spell.mana)]


## Whether the delver may use what is in reach now, as the prompt for it is shown.
func _may_use() -> bool:
	return _delver != null and _delver.get_input().enabled and not _delver.dead


func _process(delta: float) -> void:
	if _delver == null:
		return
	var target: Node2D = _target()
	var prompt: String = ""
	if target != null and _may_use():
		prompt = (
			str(target.call(&"get_prompt", _delver)) if target.has_method(&"get_prompt") else ""
		)
	_hud.show_prompt(_interact_key, prompt)
	_hud.show_run(_depth, [])
	_hud.show_gold(RunState.carried.gold)
	_hud.show_belt(_belt_counts())
	if _equipment != null:
		_hud.arrows = Quiver.shown_for(
			_delver.effects.weapon, _equipment.get_inventory().get_grid()
		)
	_hud.mana = _delver.mana
	_hud.spell = _spell_shown()
	_nameplates.speaking = _speakers.speaking()
	if _mic.talking and (_delver.dead or _ended):
		_mic.stop()
	if not _capture_dir.is_empty():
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
	_stand(facts)
	_equipment = Equipment.new()
	_equipment.name = "Equipment"
	for path in DelverPack.ARMOUR_SETS:
		_equipment.armour_sets.append(load(path) as ArmourSet)
	# The class's carrying room, as the server counts it: the pack screen read the default 22 kg
	# for every class until the playtest found a Knight shown over-burdened (decision 0069).
	_equipment.base_carry_capacity = RunState.carried.worn.base_carry_capacity
	add_child(_equipment)
	_pack.bind(_equipment, null)
	_status.text = ""
	Log.info("Online", "in as %s, peer %d" % [_delver.username, peer])
	if OS.is_debug_build():
		_start_development_run()


## Stands the player's own delver where [param facts] say, on the floor they say, and draws it.
func _stand(facts: Dictionary) -> void:
	_depth = int(facts.get("floor", 1))
	var config: FloorConfig = BiomeLadder.load_default().config_for(_depth)
	_delver = (load(DELVER_SCENE) as PackedScene).instantiate()
	_delver.name = str(int(facts.get("peer", 0)))
	_delver.peer_id = int(facts.get("peer", 0))
	_delver.username = str(facts.get("name", ""))
	_delver.position = Vector2(float(facts.get("x", 0.0)), float(facts.get("y", 0.0)))
	# The body of the class the server says the character is, so the steps this machine takes
	# ahead of the server's word are the ones the server takes.
	var definition: ClassDefinition = ClassRoster.shipped().find(
		StringName(str(facts.get("class", "")))
	)
	ClassEffects.apply_to_net_delver(_delver, definition)
	if definition != null:
		RunState.carried.worn.base_carry_capacity = definition.carry_capacity
	if not RunState.carried.all_items().is_empty():
		_delver.equip(LoadoutEffects.of(RunState.carried.worn, RunState.carried.carried_weight()))
	_delvers.add_child(_delver)
	_nameplates.own = _delver
	_speakers.listener = _delver
	_visibility.set_viewer(_delver)
	_hud.watch(_delver.get_combatant(), _delver.get_stamina(), _delver.get_torch())
	_hud.biome_name = config.biome_name
	_hud.announce(config.biome_name, "floor %d" % _depth)
	_hints.combatant = _delver.get_combatant()
	_hints.stamina = _delver.get_stamina()
	_hints.begin()
	_arrived_msec = Time.get_ticks_msec()
	_audio = OnlineAudio.new()
	_audio.name = "FloorAudio"
	add_child(_audio)
	_audio.start_online(_delver, _visibility, _things, config.ambience, config.fight_music)
	if WorldView.is_enabled():
		WorldMaterials.tint_stone(config.stone_tint)
		_view = WorldView.new()
		_view.name = "WorldView"
		add_child(_view)
		var containers: Array[Node2D] = [_things, _delvers]
		_view.show_floor(self, containers, FloorShape.new(), _visibility, _delver)


## Down the stairs: what was shown of the floor above is forgotten, and the delver stands again on
## the floor below, which grows as it is seen like the first.
func _on_floor_changed(facts: Dictionary) -> void:
	if _delver == null:
		return
	# Gone before what was shown is, or the floor above would be heard emptied of its gold.
	if _audio != null:
		_audio.free()
		_audio = null
	_things.clear()
	_stone.clear()
	_speakers.clear()
	_visibility.get_explored_map().clear()
	if _view != null:
		_view.queue_free()
		_view = null
	_delvers.remove_child(_delver)
	_delver.free()
	_delver = null
	_stand(facts)
	if _scripted != null:
		_scripted.retarget(_delver)
	AudioService.play(&"descend")


## A development build may be played from the command line instead of the keyboard, with
## [code]--steps=[/code] as [ScriptedPlayer] reads them, and pictures kept every so often in
## [code]--capture=<folder>[/code]; [code]--view-width=<metres>[/code] frames the camera closer, for
## filming. With steps, the game quits when they end.
func _start_development_run() -> void:
	var steps: PackedStringArray = PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--steps="):
			steps = argument.substr(8).split(",", false)
		elif argument.begins_with("--capture="):
			_capture_dir = argument.substr(10)
			DirAccess.make_dir_recursive_absolute(_capture_dir)
		elif argument.begins_with("--view-width="):
			# How many metres across the camera frames, closer than play's, for filming.
			ViewCamera.view_width = clampf(argument.substr(13).to_float(), 8.0, 40.0)
	if steps.is_empty():
		return
	var player: ScriptedPlayer = ScriptedPlayer.new()
	player.name = "ScriptedPlayer"
	add_child(player)
	_scripted = player
	player.aim_at = _aim_at
	player.door_wanted.connect(_use_target)
	player.use_wanted.connect(_use_target)
	player.stepped.connect(_on_development_step)
	player.leave_wanted.connect(leave)
	player.finished.connect(func() -> void: get_tree().quit(0))
	if not NetworkTime.is_initial_sync_done():
		await NetworkTime.after_sync
	player.play(_delver, steps)


## Where the nearest thing of [param kind] shown now is, for a development run's seek step: the
## nearest other delver for "delver", else the nearest of that kind that can be used (remains, a
## container); nowhere when none is shown.
func _aim_at(kind: String) -> Vector2:
	var best: Vector2 = Vector2.INF
	if _delver == null:
		return best
	var candidates: Array[Node2D] = []
	if kind == String(SightLedger.DELVER):
		for other: Node2D in _things.delvers():
			candidates.append(other)
	else:
		var usable: Dictionary = _things.usable()
		for id: int in usable:
			if String(_things.kind_of(id)) == kind:
				candidates.append(usable[id])
	var from: Vector2 = _delver.global_position
	for thing in candidates:
		if best == Vector2.INF or thing.global_position.distance_to(from) < best.distance_to(from):
			best = thing.global_position
	return best


## The steps only a development run against an instance with its test hooks knows: warp:<kind>,
## to be stood beside the nearest such thing; use:<kind>, as use; drink.
func _on_development_step(step: String) -> void:
	var parts: PackedStringArray = step.split(":")
	match parts[0]:
		"warp":
			# Everything after the step's name: a kind, player:<name> or wound:<health>.
			_feed.warp.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, step.substr(5))
		"use":
			if parts.size() > 1:
				_use_target()
		"drink":
			_feed.drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, "")
		"accept", "decline":
			if not _party.invitation.is_empty():
				_party.answered.emit(int(_party.invitation.get("number", 0)), parts[0] == "accept")
				_party.invitation = {}
		"say":
			var text: String = step.substr(4).replace("_", " ")
			_chat.spoke.emit(text.trim_prefix("/p").strip_edges(), text.begins_with("/p"))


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
	# Let go of wherever the keys are: the microphone closes whatever else is open.
	if event.is_action_released("voice"):
		_mic.stop()
	if _ended or _delver.dead or not _delver.get_input().enabled:
		return
	if event.is_action_pressed("voice") and not event.is_echo():
		_speak_aloud()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("chat"):
		_players.close()
		_chat.open()
		get_viewport().set_input_as_handled()
		return
	if _players.take(event) or _party.take(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("torch_toggle"):
		_delver.get_input().toggle_torch()
	elif event.is_action_pressed("interact"):
		_use_target()
	elif event.is_action_pressed("drink"):
		_feed.drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, "")
	elif _belt_draught(event) != &"":
		# A belt key drinks the draught on it, healing or mana; the server decides (decision 0071).
		_feed.drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, String(_belt_draught(event)))
	elif event.is_action_pressed("pause"):
		# Nothing pauses: the menu opens over the dark, and leaving from it is a death.
		_menu.open()
		get_viewport().set_input_as_handled()


## Opens the microphone while the voice key is held, if voices are on and this build can carry
## them.
func _speak_aloud() -> void:
	if not Settings.data.voice_enabled:
		_hud.show_message("Voices are off. The settings' TALK page turns them on.")
	elif not VoiceMic.is_available():
		_hud.show_message("This build cannot carry voices.")
	elif not _mic.start():
		_hud.show_message("The microphone would not open.")


## Leaves the instance on purpose: walking away from the run, which is a death, or going once it
## is over. The server lets the delver go at once rather than holding it.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	if _delver != null or _ended:
		_feed.leave.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER)
		# A moment for the word to go before the connection does.
		await get_tree().create_timer(0.3).timeout
	_link.leave()
	if _ended:
		await Online.pull_stash(Profile.data)
		SceneRouter.goto_hub()
	else:
		SceneRouter.goto_main_menu()


## Asks the server to use the thing in reach, if there is one: a door, something to search or
## take, the gate, the stairs. The server decides.
func _use_target() -> void:
	var target: Node2D = _target()
	if target == null:
		return
	for id: int in _things.usable().keys():
		if _things.usable()[id] == target:
			_feed.ask_use.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, id)
			return


## What the player could use now: the best in front of them within reach, as offline.
func _target() -> Node2D:
	if _delver == null:
		return null
	var usable: Array = _things.usable().values()
	var points: PackedVector2Array = PackedVector2Array()
	for thing: Node2D in usable:
		if thing.has_method(&"interaction_point"):
			points.append(thing.call(&"interaction_point", _delver.global_position))
		else:
			points.append(thing.global_position)
	var index: int = InteractionSelector.pick_best_index(
		_delver.global_position, _delver.get_facing_vector(), points, NetDelver.REACH
	)
	return null if index == InteractionSelector.NONE else usable[index]


## What the server says the player carries: the copy here is laid out the same, and their delver
## goes as it makes it go. Held back while the pack is open, which the server answers when it
## shuts.
func _on_packed(snapshot: Dictionary) -> void:
	if _pack.is_open():
		_pending_pack = snapshot
		return
	_lay_out(snapshot)


func _lay_out(snapshot: Dictionary) -> void:
	var carried: CarriedLoadout = RunState.carried
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	var by_id: Dictionary = {}
	for row: Variant in snapshot.get("items", []):
		if row is Dictionary:
			var item: ItemInstance = ItemInstance.from_dictionary(row as Dictionary, catalogue)
			if item != null:
				by_id[item.item_id] = item
	for pair: Array in [
		[carried.bag, snapshot.get("bag", [])], [carried.safe_box, snapshot.get("box", [])]
	]:
		var grid: InventoryGrid = pair[0]
		grid.clear()
		for cell: Variant in pair[1]:
			var row: Dictionary = cell if cell is Dictionary else {}
			var item: ItemInstance = by_id.get(str(row.get("id", "")), null)
			if item != null:
				grid.place(
					item,
					Vector2i(int(row.get("x", 0)), int(row.get("y", 0))),
					bool(row.get("r", false))
				)
	carried.worn.clear()
	for slot: Variant in snapshot.get("worn", []):
		var row: Dictionary = slot if slot is Dictionary else {}
		var item: ItemInstance = by_id.get(str(row.get("id", "")), null)
		if item != null:
			carried.worn.equip(int(row.get("slot", -1)), item)
	carried.gold = maxi(0, int(snapshot.get("gold", 0)))
	if _delver != null:
		_delver.equip(LoadoutEffects.of(carried.worn, carried.carried_weight()))
	if _equipment != null:
		_pack.refresh()


## The pack opened or shut. Shut, the server is asked to take the arrangement made in it.
func _on_pack_toggled(open: bool) -> void:
	AudioService.play(&"ui_open" if open else &"ui_close")
	_steer_if_free()
	if open or _delver == null:
		return
	_pending_pack = {}
	_feed.arrange.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, DelverPack.layout_of(RunState.carried))


func _on_item_dropped(item: ItemInstance) -> void:
	_feed.drop.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, item.item_id)


func _on_use_requested(item: ItemInstance) -> void:
	if item != null and item.definition is DraughtItem:
		_feed.drink.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, "")
	else:
		_pack.show_message("That cannot be used down here yet.")


## The keyboard steers only while nothing is open over the floor and the delver can act.
func _steer_if_free() -> void:
	if _delver == null:
		return
	var free: bool = not _pack.is_open() and not _menu.is_open() and not _chat.is_open()
	free = free and not _ended
	_delver.get_input().enabled = free and not _delver.dead


## The draught a belt key pressed in [param event] drinks, by kind, or nothing: only draughts are
## drunk from the belt online.
func _belt_draught(event: InputEvent) -> StringName:
	for index in GameSettings.BELT_SIZE:
		if event.is_action_pressed(GameSettings.BELT_KEYS[index]):
			var kind: StringName = Settings.data.belt[index]
			var base: ItemDefinition = Profile.get_catalogue().find_definition(kind)
			if base is DraughtItem or base is ManaDraughtItem:
				return kind
	return &""


func _belt_counts() -> Array[int]:
	var counts: Array[int] = []
	for kind in Settings.data.belt:
		counts.append(0 if kind == &"" or _equipment == null else _equipment.count_kind(kind))
	return counts


## Something said reached the player: listed, and written over the speaker's head if they see
## them, or over their own.
func _on_heard(line: Dictionary) -> void:
	var shown: String = _chat.hear(line)
	if bool(line.get("own", false)):
		_nameplates.show_said(Nameplates.OWN, shown)
	elif line.has("who"):
		_nameplates.show_said(int(line["who"]), shown)


## The player chose what to do about another they see: invite, mute, unmute, block or report.
func _on_player_chosen(action: String, thing_id: int) -> void:
	if action == "invite":
		_talk.invite.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, thing_id)
	else:
		_talk.act.rpc_id(MultiplayerPeer.TARGET_PEER_SERVER, action, thing_id, 0)


## How hurt the server says the player is.
func _on_vitals(state: Dictionary) -> void:
	if _delver == null:
		return
	var health: HealthPool = _delver.get_combatant().get_health()
	health.mirror(float(state.get("hp", health.get_current())), float(state.get("max", 130.0)))
	if bool(state.get("dead", false)) and not _delver.dead:
		_delver.take_effect(NetworkTime.tick, &"death", 0.0)
		_steer_if_free()


## Something the server decided that moves the delver: worked into its steps from that tick on.
func _on_effect(tick: int, kind: StringName, amount: float) -> void:
	if _delver != null:
		_delver.take_effect(tick, kind, amount)
		_steer_if_free()


## The run is over. The player is told what it came to, and goes back to the camp.
func _on_run_ended(outcome: String, summary: Dictionary) -> void:
	_ended = true
	Online.note_contracts(summary)
	_steer_if_free()
	_pack.set_open(false)
	_menu.close()
	var text: String = str(summary.get("told", ""))
	if text.is_empty():
		match outcome:
			"extracted":
				text = "Out of the dark."
			"died":
				text = "You died in the dark."
			_:
				text = "You walked away from the dark."
	var home: int = (
		(summary.get("to_stash", []) as Array).size() if summary.get("to_stash") is Array else 0
	)
	if outcome == "extracted":
		text += " %d brought home, %d gold banked." % [home, int(summary.get("gold_banked", 0))]
	_hud.announce(text, "")
	_hud.show_message(text)
	AudioService.play(&"extract" if outcome == "extracted" else &"death")
	# For the statistics, if the player said yes (decision 0063).
	Telemetry.note_run(
		outcome if outcome in ["extracted", "died"] else "abandoned",
		_depth,
		BiomeLadder.load_default().config_for(_depth).resource_path.get_file().get_basename(),
		int((Time.get_ticks_msec() - _arrived_msec) / 1000),
		true
	)
	var lesson: bool = outcome == "died" and _hints.notice_death()
	await get_tree().create_timer(DEATH_LESSON_SECONDS if lesson else END_SECONDS).timeout
	leave()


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
	if _ended:
		await Online.pull_stash(Profile.data)
		SceneRouter.goto_hub()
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
