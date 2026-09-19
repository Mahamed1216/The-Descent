extends Node
## Captures the darkness sandbox at each Phase 2 acceptance condition.
##
## Darkness has a failure mode the test suite cannot catch: the visibility rules
## can be correct while the screen still shows something it should not, or shows
## nothing at all. These images are the visual half of the evidence.
##
## Run from the repository root, windowed, because a headless process renders
## nothing to capture:
##
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_darkness.tscn -- --output-dir=<folder>
##
## This is a scene rather than a `--script` entry point on purpose: Godot does
## not start autoloads for `--script`, so `Log` and the rest would be missing and
## every scene that uses them would fail to compile.

const SANDBOX: String = "res://src/scenes/sandbox/sandbox.tscn"
const SETTLE_FRAMES: int = 24
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

var _output_dir: String = "user://darkness_captures"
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

	_sandbox = load(SANDBOX).instantiate()
	add_child(_sandbox)
	await get_tree().process_frame
	await get_tree().process_frame
	_player = _sandbox.get_node("Player")

	# 1. Starting chamber, torch lit. A readable pool of light, black beyond it.
	_player.global_position = Vector2(-240.0, 80.0)
	await _capture("01_torch_lit")

	# 2. The same spot with the torch out. Nothing should remain readable.
	_torch().lit = false
	await _capture("02_torch_out")
	_torch().lit = true

	# 3. In the east doorway. The adjacent room has no light of its own and must
	#    stay black despite being in plain line of sight.
	_player.global_position = Vector2(152.0, 0.0)
	await _capture("03_unlit_adjacent_room")

	# 4. The same doorway with the east brazier lit.
	_brazier("EastBrazier").lit = true
	await _capture("04_adjacent_room_lit")
	_brazier("EastBrazier").lit = false

	# 5. Below the north door, which is shut. A brazier burns behind it and the
	#    room must be completely black.
	_player.global_position = Vector2(0.0, -240.0)
	await _capture("05_closed_door")

	# 6. The same spot with the door open.
	_sandbox.get_node("NorthDoor").closed = false
	await _capture("06_open_door")

	# 7. Looking down the long west corridor, which must end in black well
	#    before it ends in geometry.
	_player.global_position = Vector2(-560.0, 0.0)
	await _capture("07_long_corridor")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _torch() -> Torch:
	return _player.get_node("CarriedTorch") as Torch


func _brazier(brazier_name: String) -> Torch:
	return _sandbox.get_node(brazier_name) as Torch


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var image: Image = get_viewport().get_texture().get_image()
	var path: String = "%s/%s.png" % [_output_dir, label]
	if image.save_png(path) != OK:
		push_error("failed to write %s" % path)
	else:
		print("captured %s" % label)
