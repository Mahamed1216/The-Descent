extends Node2D
## A playable generated floor.
##
## Takes the seed from [RunState], generates a plan, and builds it. The seed is
## shown on screen: a floor that misbehaves can be reproduced exactly by
## starting a run with the same number, which is the whole reason nothing in
## generation is allowed to touch an unseeded random source.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"

var _plan: FloorPlan = null
var _built: FloorBuilder.Built = null

@onready var _player: Player = %Player
@onready var _camera: Camera2D = %Camera
@onready var _visibility: VisibilityController = %Visibility
@onready var _readout: Label = %Readout
@onready var _geometry: Node2D = %Geometry


func _ready() -> void:
	if RunState.phase != RunState.Phase.IN_RUN:
		# Launched directly rather than from a menu. Start a run so the scene is
		# playable on its own during development.
		RunState.start_run(DeterministicRng.seed_from_text(""))

	if not _generate():
		return

	_built = FloorBuilder.build(_plan, _load_config(), _geometry, _visibility)
	_built.extraction.extracted.connect(_on_extracted)

	_player.global_position = _plan.entrance_position
	_visibility.set_viewer(_player)
	_player.died.connect(_on_player_died)

	# Offering the player to a creature tells it nothing. Whether it ever knows
	# anything depends entirely on light, line of sight, range and noise.
	for enemy in _built.enemies:
		enemy.set_sense_candidate(_player)

	Log.info("Floor", "%s, %d creatures" % [_plan.describe(), _built.enemies.size()])


func _process(_delta: float) -> void:
	_camera.global_position = _player.global_position.round()
	_readout.text = _describe_state()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_reload_run") and OS.is_debug_build():
		# Reroll the floor, for looking at many layouts quickly.
		RunState.start_run(DeterministicRng.seed_from_text(""))
		SceneRouter.goto(scene_file_path)


func _load_config() -> FloorConfig:
	return load(CONFIG_PATH) as FloorConfig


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


func _on_extracted(_actor: Node) -> void:
	Log.info("Floor", "extraction reached, returning to boot")
	SceneRouter.goto_boot()


## Dying ends the run with nothing secured. Phase 6 adds what that costs.
func _on_player_died() -> void:
	RunState.end_run(false)
	Log.info("Floor", "the run ended in the dark")
	await get_tree().create_timer(1.5).timeout
	SceneRouter.goto_boot()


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
