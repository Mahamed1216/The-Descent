extends Node2D
## A playable generated floor.
##
## Takes the seed from [RunState], generates a plan, and builds it. The seed is
## shown on screen: a floor that misbehaves can be reproduced exactly by
## starting a run with the same number, which is the whole reason nothing in
## generation is allowed to touch an unseeded random source.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const GROUND_ITEM_SCENE: String = "res://src/scenes/items/ground_item.tscn"

## Where something dropped out of the pack lands, from the delver's feet, and how loud it is
## set down.
const DROP_OFFSET: Vector2 = Vector2(0.0, 14.0)
const DROP_LOUDNESS: float = 140.0
## How near a fallen arrow must land to one already lying to be gathered with it, in pixels: arrows
## loosed at one door lie as one bundle, not a carpet of them. Decision 0070.
const ARROWS_GATHER: float = 40.0

## How long a death stays on screen before the camp, in seconds; longer the first time, while what
## a death costs is told (decision 0060).
const DEATH_SECONDS: float = 1.5
const DEATH_LESSON_SECONDS: float = 6.0

## The biome this floor is, found on the [BiomeLadder] by the floor the run is on.
var config: FloorConfig:
	get:
		if _config == null:
			_config = BiomeLadder.load_default().config_for(RunState.floor_number)
		return _config

var _plan: FloorPlan = null
var _built: FloorBuilder.Built = null
var _config: FloorConfig = null

## The interact key's name, for the hud's prompt. Read once from the input map.
var _interact_key: String = ""
## What notices the moment each first lesson matters.
var _hints: HintWatch = null
## When the floor was arrived on, for how long it took (decision 0063).
var _arrived_msec: int = 0

@onready var _player: Player = %Player
@onready var _camera: Camera2D = %Camera
@onready var _visibility: VisibilityController = %Visibility
@onready var _readout: PixelLabel = %Readout
@onready var _geometry: Node2D = %Geometry
@onready var _inventory: InventoryScreen = %InventoryScreen
@onready var _run_hud: RunHud = %RunHud
@onready var _floor_labels: FloorLabels = %FloorLabels
@onready var _map: MapScreen = %Map
@onready var _hud: CanvasLayer = $Hud
@onready var _run_menu: RunMenu = $RunMenuLayer/RunMenu
@onready var _lock_marker: LockMarker = %LockMarker


func _ready() -> void:
	if RunState.phase != RunState.Phase.IN_RUN:
		# Launched directly rather than from a menu. Start a run so the scene is
		# playable on its own during development.
		RunState.start_run(DeterministicRng.seed_from_text(""))

	if not _generate():
		return
	_arrived_msec = Time.get_ticks_msec()

	# Where every step, swing and alarm is announced, for the creatures that hear by it and
	# the floor's sound alike. Made before anything that listens to it is built.
	var bus: NoiseBus = NoiseBus.new()
	bus.name = "NoiseBus"
	add_child(bus)

	_built = FloorBuilder.build(_plan, _load_config(), _geometry, _visibility)
	_built.extraction.extracted.connect(_on_extracted)
	if _built.descent != null:
		_built.descent.descended.connect(_on_descended)

	_player.global_position = _plan.entrance_position
	_apply_class()
	_apply_organ_vision()
	_visibility.set_viewer(_player)
	_player.died.connect(_on_player_died)
	_player.get_supplies().climbed_out.connect(_on_climbed_out)

	_give_torch()
	_inventory.bind(_player.get_node("Equipment"), _player.get_supplies())
	_inventory.toggled.connect(_on_inventory_toggled)
	_inventory.item_dropped.connect(_on_item_dropped)
	_player.archery.arrow_fell.connect(_on_arrow_fell)
	_run_menu.floor_number = _plan.depth
	_run_menu.toggled.connect(func(_open: bool) -> void: _player.input_enabled = _may_steer())
	_run_menu.abandon_confirmed.connect(_on_run_abandoned)

	# Offering the player to a creature tells it nothing. Whether it ever knows
	# anything depends entirely on light, line of sight, range and noise.
	for enemy in _built.enemies:
		enemy.set_sense_candidate(_player)

	_run_hud.watch(_player.get_combatant(), _player.get_stamina(), _player.get_torch())
	_interact_key = RunHud.key_label(&"interact")
	_player.told.connect(_run_hud.show_message)
	# The hud is hidden behind the pack, so what using something from it says is said on
	# the pack as well.
	_player.told.connect(_inventory.show_message)
	_floor_labels.watch(_player)
	_lock_marker.watch(_player.get_node("LockOn"))
	_bind_map()
	# Where the run has got to: named on the hud, and across the screen on arriving.
	_run_hud.biome_name = config.biome_name
	_run_hud.announce(config.biome_name, "floor %d" % _plan.depth)
	_watch_for_lessons()
	if WorldView.is_enabled():
		WorldMaterials.tint_stone(config.stone_tint)
		_show_in_3d()

	# Offline the floor's treasure is hidden here. Online a run is played in an instance, never on
	# this floor (decision 0055).
	_place_treasure()

	var sound: FloorAudio = FloorAudio.new()
	sound.name = "FloorAudio"
	add_child(sound)
	sound.start(_player, _visibility, config.ambience, config.fight_music)

	Log.info("Floor", "%s, %d creatures" % [_plan.describe(), _built.enemies.size()])


## Watches for the moment each first lesson matters, and tells it once (decision 0060). Only what
## the player is shown: the use key's prompt, a creature the dark does not conceal, the gate or the
## stairs lit and in sight.
func _watch_for_lessons() -> void:
	_hints = HintWatch.new()
	_hints.name = "Hints"
	_hints.hud = _run_hud
	_hints.combatant = _player.get_combatant()
	_hints.stamina = _player.get_stamina()
	_hints.target_of = func() -> Node:
		var target: Node = _player.get_interaction_target()
		return target if _prompt_for(target) != "" else null
	_hints.covered = func() -> bool:
		return _inventory.is_open() or _map.is_open() or _run_menu.is_open()
	_hints.visibility = _visibility
	_hints.watch_landmark(_built.extraction, HintBook.GATE, ExtractionPoint.SIZE * 0.5)
	if _built.descent != null:
		_hints.watch_landmark(_built.descent, HintBook.STAIRS, DescentPoint.SIZE * 0.5)
	add_child(_hints)
	_hints.begin()


## Draws the floor in 3D rather than in 2D. Only the picture changes: every rule of the
## floor goes on running on its plane exactly as it did; see decision 0020.
func _show_in_3d() -> void:
	var view: WorldView = WorldView.new()
	view.name = "WorldView"
	add_child(view)
	var containers: Array[Node2D] = [_geometry, self]
	var config: FloorConfig = _load_config()
	var shape: FloorShape = FloorBuilder.shape_of(_plan, config)
	view.show_floor(
		self, containers, shape, _visibility, _player, FloorDressing.lay(_plan, config, shape)
	)


func _process(_delta: float) -> void:
	_camera.global_position = _player.global_position.round()
	_run_hud.show_run(_plan.depth if _plan != null else 1, RunState.get_keys())
	_run_hud.show_prompt(_interact_key, _prompt_for(_player.get_interaction_target()))
	var equipment: Equipment = _player.get_node("Equipment")
	_run_hud.show_belt(_belt_counts(equipment))
	_run_hud.arrows = Quiver.shown_for(_player.weapon, equipment.get_inventory().get_grid())
	_run_hud.mana = _player.spellcasting.mana
	_run_hud.spell = _player.spellcasting.describe()
	_run_hud.show_gold(0 if RunState.carried == null else RunState.carried.gold)
	var supplies: Supplies = _player.get_supplies()
	if supplies.is_climbing():
		_run_hud.show_progress("Climbing out", supplies.climb_progress())
	else:
		_run_hud.show_progress("", 0.0)
	if _readout.visible:
		_readout.text = _describe_state()


## How many of each belt slot's kind the pack holds, slot by slot.
static func _belt_counts(equipment: Equipment) -> Array[int]:
	var counts: Array[int] = []
	for kind in Settings.data.belt:
		counts.append(0 if kind == &"" else equipment.count_kind(kind))
	return counts


## What pressing the interact key would do now, or nothing while the player cannot
## act: a prompt over a dead body's hands, or behind an open pack, would offer
## something that cannot be done.
func _prompt_for(target: Node) -> String:
	if target == null or not _player.input_enabled or _player.get_supplies().is_climbing():
		return ""
	if not _player.get_combatant().can_act():
		return ""
	if target.has_method("get_prompt"):
		return str(target.call("get_prompt", _player))
	return ""


## Gives the map the floor's shape, the memory it fills from, and the architecture
## worth marking once seen.
func _bind_map() -> void:
	_map.bind(FloorBuilder.map_of(_plan, _load_config()), _visibility.get_explored_map(), _player)
	for door in _built.doors:
		var across: bool = door.side == RoomSide.Side.NORTH or door.side == RoomSide.Side.SOUTH
		_map.add_landmark(door.global_position, &"door_h" if across else &"door_v")
	_map.add_landmark(_built.extraction.global_position, &"exit")
	if _built.descent != null:
		_map.add_landmark(_built.descent.global_position, &"stairs")


func _unhandled_input(event: InputEvent) -> void:
	# Escape with nothing else open: the pack and the map shut themselves on it and take
	# it, so the menu only ever opens over the floor itself.
	if event.is_action_pressed("pause") and _may_open_menu():
		_run_menu.open()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_readout") and OS.is_debug_build():
		# Everything the player is not allowed to know, for whoever is building
		# the floor rather than descending it.
		_readout.visible = not _readout.visible
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("debug_reload_run") and OS.is_debug_build():
		# Reroll the floor, for looking at many layouts quickly.
		RunState.start_run(DeterministicRng.seed_from_text(""))
		SceneRouter.goto(scene_file_path)


## Hands the player the light they descend with.
##
## Without this a run is an eleven pixel bubble in total darkness: the carried
## torch only ever existed in the Phase 2 sandbox, so the actual game had none
## and F and G were bound to nothing. The vertical slice requires carrying one.
func _give_torch() -> void:
	var torch: Torch = load(TORCH_SCENE).instantiate()
	torch.name = "CarriedTorch"
	torch.add_to_group("torch")
	_geometry.add_child(torch)
	# Hosted by the geometry, so putting it down leaves it in the level rather
	# than under the player who walked away from it.
	_player.attach_torch(torch, _geometry)

	# One light node whose character comes from whatever is equipped, its reach
	# included. A radius set here would be overwritten a line later and was, which
	# is how the carried torch came to light nearly as far as a brazier while a
	# constant in this file claimed it did not. Asked for after attaching, because
	# there is nothing to configure until it exists.
	var equipment: Equipment = _player.get_node("Equipment")
	_player.set_light_item(equipment.get_loadout().get_light())


## Gives the player the body of their character's class: its health, stamina, pace and carrying
## room (decision 0069). A run with no character (a test, a capture) keeps the authored body.
func _apply_class() -> void:
	var character: Character = Profile.data.character
	if character == null:
		return
	ClassEffects.apply_to_body(_player, ClassRoster.shipped().find(character.class_id))
	# Drawn as its class's body, in the colours it was made in (decision 0072).
	_player.body = CharacterModels.body_of(character.class_id)
	_player.look = character.get_look()


## Rebuilds how the player sees, from whatever surgery they have had.
##
## Composed into a copy rather than written into the authored resource, so an
## organ installed once does not follow every later run around, and removing it
## really does put vision back where it was.
func _apply_organ_vision() -> void:
	var organ: OrganItem = null
	if Profile.data.installed_organ != null:
		organ = Profile.data.installed_organ.definition as OrganItem

	_visibility.apply_vision_profile(OrganEffects.compose(_visibility.vision_profile, organ))
	OrganEffects.apply_to_body(_player, organ)
	if organ != null:
		Log.info("Floor", "descending with %s installed" % organ.display_name)


func _exit_tree() -> void:
	# The menu and the hub are not in any biome.
	WorldMaterials.tint_stone(Color.WHITE)


func _load_config() -> FloorConfig:
	return config


func _generate() -> bool:
	var rng: DeterministicRng = RunState.rng_for("dungeon")
	if rng == null:
		Log.error("Floor", "no run is active")
		return false

	var result: FloorGenerator.Result = FloorGenerator.generate(
		_load_config(), rng, RunState.floor_number, RunState.run_seed
	)
	if not result.is_ok():
		# Refused rather than half built: a floor that broke its own contract
		# would strand the player somewhere unreachable.
		Log.error("Floor", "generation failed: %s" % ", ".join(result.problems))
		return false

	_plan = result.plan
	return true


## Takes control away while the bag is open.
##
## Packing is not something to do while walking, and an open screen the player
## can still steer behind would make every sort a free reposition. The floor does
## this rather than the screen, because only the floor knows whose bag it is.
## Lays what was dropped out of the pack on the floor at the delver's feet, where it lies like
## any loot and can be picked up again; set down, it makes a little noise.
func _on_item_dropped(item: ItemInstance) -> void:
	var ground: GroundItem = (load(GROUND_ITEM_SCENE) as PackedScene).instantiate()
	ground.setup(item)
	_geometry.add_child(ground)
	ground.global_position = _player.global_position + DROP_OFFSET
	NoiseBus.announce(_player, ground.global_position, DROP_LOUDNESS, &"drop")


## Lays an arrow that fell whole where it stopped: with a bundle already lying close by if it has
## room, or as a bundle of its own. Lying there it is loot like any other, seen only where the
## dark lets it be.
func _on_arrow_fell(bundle: ItemInstance, at: Vector2) -> void:
	for node in get_tree().get_nodes_in_group(GroundItem.GROUP):
		var lying: GroundItem = node as GroundItem
		if lying == null or lying.global_position.distance_to(at) > ARROWS_GATHER:
			continue
		if Quiver.merge(lying.get_item(), bundle):
			lying.setup(lying.get_item())
			return
	var ground: GroundItem = (load(GROUND_ITEM_SCENE) as PackedScene).instantiate()
	ground.setup(bundle)
	_geometry.add_child(ground)
	ground.global_position = at


func _on_inventory_toggled(open: bool) -> void:
	AudioService.play(&"ui_open" if open else &"ui_close")
	_player.input_enabled = _may_steer()
	# The readout and the control hints would otherwise show through the pack and
	# collide with its own hint line. There is only so much room at 320x180.
	_hud.visible = not open


## Whether the player may be steered: alive, still on the floor, and with no screen over
## the floor. Asked whenever a screen shuts, so shutting one never hands a dead body or a
## player already out of the floor back its controls.
func _may_steer() -> bool:
	if RunState.phase != RunState.Phase.IN_RUN or _player.get_combatant().is_dead():
		return false
	return not _inventory.is_open() and not _run_menu.is_open()


## Whether Escape may open the menu: during the run, while alive, with nothing else open.
func _may_open_menu() -> bool:
	if RunState.phase != RunState.Phase.IN_RUN or _player.get_combatant().is_dead():
		return false
	return not _inventory.is_open() and not _map.is_open() and not _run_menu.is_open()


## Giving up the run from the menu. Settled exactly as a death: only walking out through
## the gate or climbing out brings anything home, and a run that could be left from a
## menu with its loot would make dying optional.
func _on_run_abandoned() -> void:
	if RunState.phase != RunState.Phase.IN_RUN:
		return
	RunState.end_run(false)
	await _settle(RunOutcome.Kind.ABANDONED)
	Log.info("Floor", "the run was abandoned")
	SceneRouter.goto_hub()


## Going deeper. Everything carried stays carried and goes back at risk.
##
## The floor is rebuilt rather than added to, and the run's items survive it
## because they live in [RunState] rather than in the scene being torn down.
func _on_descended(_actor: Node, floor_number: int) -> void:
	Log.info("Floor", "descending to floor %d" % floor_number)
	AudioService.play(&"descend")
	SceneRouter.goto(scene_file_path)


## Getting out alive. The run is settled and what it carried reaches the stash.
func _on_extracted(_actor: Node) -> void:
	AudioService.play(&"extract")
	await _settle(RunOutcome.Kind.EXTRACTED)
	SceneRouter.goto_hub()


## Climbing out on a rope: as much an extraction as walking through the gate, and
## settled the same way.
func _on_climbed_out() -> void:
	RunState.end_run(true)
	_on_extracted(_player)


## Dying. Everything carried and worn is forfeit, minus the safe box and
## whatever a policy or a relic protects.
func _on_player_died() -> void:
	# The dungeon did not wait: a player can die standing in the menu, or in the pack, and a
	# dead body packs nothing.
	_run_menu.close()
	if _inventory.is_open():
		_inventory.set_open(false)
	var lesson: bool = _hints != null and _hints.notice_death()
	RunState.end_run(false)
	await _settle(RunOutcome.Kind.DIED)
	Log.info("Floor", "the run ended in the dark")
	await get_tree().create_timer(DEATH_LESSON_SECONDS if lesson else DEATH_SECONDS).timeout
	SceneRouter.goto_hub()


## Works out what the run was worth and pays it into the stash.
##
## Settlement is refused for a run id already paid, so arriving here twice by any
## route cannot duplicate anything.
func _settle(outcome: int) -> void:
	var result: RunSettlement.Result = RunSettlement.settle(
		RunState.carried, outcome, Profile.data.policies
	)
	var gained: Array[ItemInstance] = Profile.settle_run(RunState.run_id, result)
	# For the statistics, if the player said yes (decision 0063).
	Telemetry.note_run(
		RunOutcome.to_name(outcome),
		_plan.depth,
		config.resource_path.get_file().get_basename(),
		int((Time.get_ticks_msec() - _arrived_msec) / 1000),
		false
	)

	Log.info(
		"Floor",
		(
			"run %s: %s, %d item(s) banked"
			% [RunOutcome.to_name(outcome), result.describe(), gained.size()]
		)
	)


func _describe_state() -> String:
	if _plan == null:
		return "floor generation failed, see the log"

	var keys: Array = RunState.get_keys()
	var armed: int = 0
	for trap in _built.traps:
		if trap.is_armed():
			armed += 1

	return (
		"\n"
		. join(
			PackedStringArray(
				[
					"seed      %d" % RunState.run_seed,
					"floor     %d" % _plan.depth,
					"rooms     %d, doors %d" % [_plan.rooms.size(), _plan.doors.size()],
					(
						"route     %d rooms to extraction"
						% _plan.route_length(_plan.entrance_index, _plan.extraction_index)
					),
					"traps     %d armed of %d" % [armed, _built.traps.size()],
					"creatures %d alive of %d" % [_living_enemies(), _built.enemies.size()],
					(
						"health    %d%%"
						% roundi(_player.get_combatant().get_health().get_ratio() * 100.0)
					),
					"keys      %s" % ("none" if keys.is_empty() else ", ".join(keys)),
					"explored  %d cells" % _visibility.get_explored_map().get_explored_count(),
					"fps       %d" % Engine.get_frames_per_second(),
				]
			)
		)
	)


func _living_enemies() -> int:
	var alive: int = 0
	for enemy in _built.enemies:
		if is_instance_valid(enemy) and not enemy.get_combatant().is_dead():
			alive += 1
	return alive


## Hides the floor's treasure in its sources, offline, in the order the server would be told of
## them: urns, then containers, then bodies, then gold. Online the server does this, from a seed
## the client never sees. Decision 0042.
func _place_treasure() -> void:
	var catalogue: ItemCatalogue = Profile.get_catalogue()
	if catalogue == null or catalogue.treasure == null:
		return
	var tables: Array[LootTable] = []
	var holders: Array[LootSource] = []
	for urn in _built.urns:
		tables.append(urn.loot_table)
		holders.append(urn)
	for container in _built.containers:
		tables.append(container.loot_table)
		holders.append(container)
	for enemy in _built.enemies:
		tables.append(enemy.definition.loot_table)
		holders.append(enemy.get_node_or_null("%Corpse") as LootSource)
	var hidden: Dictionary = catalogue.treasure.roll(
		tables, _plan.depth, catalogue.library, RunState.rng_for_floor("treasure")
	)
	for index: int in hidden:
		var holder: LootSource = holders[index]
		if holder != null:
			holder.treasure.assign(hidden[index])
