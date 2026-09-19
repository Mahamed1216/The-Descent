extends Node
## Captures what the Eye of Cthulhu does to a real floor.
##
## The Phase 7 acceptance criterion is that an organ "changes darkness behavior".
## Darkness is the one system in this project where a passing test has repeatedly
## coexisted with a wrong screen: a clipping bug once produced a wholly black
## frame while every visibility test passed.
##
## Four frames, the same two rooms seen twice. The pairs are the whole design: an
## unlit room is black to ordinary eyes and readable to the organ, and a lit room
## is the other way round.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_organ.tscn -- --output-dir=<folder>

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const EYE: StringName = &"eye_of_cthulhu"
const SETTLE_FRAMES: int = 14
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

var _output_dir: String = "user://organ_captures"
var _floor: Node2D = null
var _base: VisionProfile = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	RunState.start_run(2468)
	_floor = load(FLOOR_SCENE).instantiate()
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame

	var plan: FloorPlan = _floor.get("_plan")
	var player: Player = _floor.get_node("%Player")
	var visibility: VisibilityController = _floor.get_node("%Visibility")
	_base = visibility.vision_profile

	# The organ's advantage only means anything with no torch of your own.
	player.get_torch().lit = false

	var dark: int = _room_with(plan, FloorPlan.Lighting.DARK)
	var lit: int = _room_with(plan, FloorPlan.Lighting.LIT)

	if dark != -1:
		player.global_position = _centre_of(plan, dark)
		visibility.apply_vision_profile(_base)
		await _capture("01_unlit_room_ordinary_eyes")

		visibility.apply_vision_profile(OrganEffects.compose(_base, _eye()))
		await _capture("02_unlit_room_with_the_eye")

	if lit != -1:
		player.global_position = plan.rooms[lit].lights[0]
		visibility.apply_vision_profile(_base)
		await _capture("03_lit_room_ordinary_eyes")

		visibility.apply_vision_profile(OrganEffects.compose(_base, _eye()))
		await _capture("04_lit_room_dazzled")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _eye() -> OrganItem:
	return Profile.get_catalogue().find_definition(EYE)


## First room with the given lighting that has somewhere to stand, or -1.
func _room_with(plan: FloorPlan, lighting: int) -> int:
	for index in plan.rooms.size():
		if index == plan.entrance_index:
			continue
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		if room.lighting != lighting:
			continue
		if lighting == FloorPlan.Lighting.LIT and room.lights.is_empty():
			continue
		return index
	return -1


func _centre_of(plan: FloorPlan, index: int) -> Vector2:
	var room: FloorPlan.PlacedRoom = plan.rooms[index]
	return plan.cell_origin(room.cell) + Vector2(plan.cell_size) * 0.5


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
