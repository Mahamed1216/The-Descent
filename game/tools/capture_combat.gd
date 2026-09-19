extends Node
## Captures combat and creature behaviour as images.
##
## Following the Phase 2 and Phase 3 precedent: the test suite cannot catch a
## bug that renders wrong, and a darkness clipping bug once produced a wholly
## black screen while every visibility test passed. The eye glint in particular
## has three separate ways to fail silently, all of which look identical to
## "working", so it is checked by eye rather than by assertion.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_combat.tscn -- --output-dir=<folder>

const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const SANDBOX: String = "res://src/scenes/sandbox/sandbox.tscn"
const SETTLE_FRAMES: int = 18
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

const ROSTER: Array[String] = [
	"res://src/resources/enemies/skeleton_rattler.tres",
	"res://src/resources/enemies/skeleton_warrior.tres",
	"res://src/resources/enemies/bone_hulk.tres",
]

var _output_dir: String = "user://combat_captures"
var _sandbox: Node = null
var _player: Node2D = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	RunState.start_run(4242)
	_sandbox = load(SANDBOX).instantiate()
	add_child(_sandbox)
	await get_tree().process_frame
	await get_tree().process_frame
	_player = _sandbox.get_node("Player")
	_player.global_position = Vector2(-240.0, 80.0)

	# The three variants side by side, lit, so silhouettes can be compared.
	# Kept inside the starting chamber, which runs to y = 160.
	var spawned: Array[Enemy] = []
	for index in ROSTER.size():
		var enemy: Enemy = load(ENEMY_SCENE).instantiate()
		enemy.definition = load(ROSTER[index])
		_sandbox.add_child(enemy)
		enemy.global_position = Vector2(-400.0 + float(index) * 160.0, 280.0)
		enemy.set_facing(Vector2.UP)
		spawned.append(enemy)
	await _capture("01_three_variants")

	# Wounded, so the health bars and the hurt colouring show.
	for enemy in spawned:
		enemy.receive_attack(DamagePacket.new(18.0, DamageType.Kind.SLASH, 0.0))
	await _capture("02_wounded")

	# Torch out. Creatures that have not noticed the player must vanish
	# completely, with no glint, because none of them is alerted.
	var torch: Torch = _player.get_node("CarriedTorch")
	torch.lit = false
	await _capture("03_unalerted_in_darkness")

	# Now alerted. Only then may the eyes show, and only in line of sight.
	# Captured promptly, because awareness decays and an alerted creature closes
	# on the player until it walks into their personal glow and is simply lit.
	for enemy in spawned:
		enemy.set_sense_candidate(_player)
		_alert(enemy)
	await _capture("04_alerted_eye_glints", 3)

	torch.lit = true
	await _capture("05_relit")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## Brings a creature to full awareness, as though it had just seen the player.
func _alert(enemy: Enemy) -> void:
	var lit: Array[LightSource] = [LightSource.new(_player.global_position, 200.0)]
	enemy.get_perception().sense(
		enemy.global_position,
		enemy.get_facing_vector(),
		_player.global_position,
		enemy.definition.perception_profile,
		PackedVector2Array(),
		lit,
		1.0
	)


func _capture(label: String, settle: int = SETTLE_FRAMES) -> void:
	for i in settle:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
