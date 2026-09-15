extends Node
## Captures a generated floor from several viewpoints.
##
## Procedural generation fails in ways a test does not describe well: a floor
## can satisfy every rule and still read as a mess. These images are how a
## layout is judged.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_floor.tscn -- --output-dir=<folder> --seed=1234

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const SETTLE_FRAMES: int = 20
const WINDOW_SIZE: Vector2i = Vector2i(1280, 720)

var _output_dir: String = "user://floor_captures"
var _seed: int = 1234
var _floor: Node = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--seed="):
			_seed = argument.trim_prefix("--seed=").to_int()
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	RunState.start_run(_seed)
	_floor = load(FLOOR_SCENE).instantiate()
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame

	var plan: FloorPlan = _floor.get("_plan")
	var player: Node2D = _floor.get_node("Player")
	print(plan.describe())

	# At the entrance, torchless, as a run actually begins.
	await _capture("01_entrance_dark")

	# With a torch, to read the room the player is standing in.
	var torch: Torch = load("res://src/scenes/vision/torch.tscn").instantiate()
	torch.radius = 80.0
	torch.add_to_group("torch")
	player.add_child(torch)
	torch.position = Vector2(0.0, -6.0)
	await _capture("02_entrance_lit")

	# The extraction chamber.
	player.global_position = plan.extraction_position
	await _capture("03_extraction")

	# The whole floor, lit and pulled back, so the layout can be judged.
	_floor.get_node("Darkness").color = Color(1, 1, 1, 1)
	_floor.get_node("ShadowOverlay").visible = false
	var camera: Camera2D = _floor.get_node("Camera")
	camera.zoom = Vector2(0.22, 0.22)
	_floor.set_process(false)
	camera.global_position = _floor_centre(plan)
	await _capture("04_layout_overview")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _floor_centre(plan: FloorPlan) -> Vector2:
	var bounds: Rect2 = Rect2(plan.cell_origin(plan.rooms[0].cell), Vector2(plan.cell_size))
	for room in plan.rooms:
		bounds = bounds.merge(Rect2(plan.cell_origin(room.cell), Vector2(plan.cell_size)))
	return bounds.get_center()


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
