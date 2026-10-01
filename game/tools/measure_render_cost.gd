extends Node
## Measures what a real floor costs to draw, frame by frame.
##
## Lighting changes are paid for in frame time, and a capture's frame counter is no
## measure of it: a capture renders a handful of frames on a busy machine. This walks
## the player to a few places on a generated floor, lets each settle, then times a few
## hundred frames with vsync off and no frame cap, and prints the mean and the slowest.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/measure_render_cost.tscn -- --seed=1234 --frames=300 [--view=2d] [--walk]
##       [--quality=low|medium|high]
##
## Compare two builds on the same machine, one straight after the other. The numbers
## mean nothing across machines.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const SETTLE_FRAMES: int = 30

var _seed: int = 1234
var _frames: int = 300
## Whether the floor is drawn in 3D, as the project chooses, or forced to 2D with `--view=2d`.
var _view: String = ""
## Whether the player paces back and forth while the frames are timed, with `--walk`, so the
## sight sweep that runs on every step is paid for as it is in play.
var _walk: bool = false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			_seed = argument.trim_prefix("--seed=").to_int()
		elif argument.begins_with("--frames="):
			_frames = argument.trim_prefix("--frames=").to_int()
		elif argument.begins_with("--view="):
			_view = argument.trim_prefix("--view=")
		elif argument == "--walk":
			_walk = true
		elif argument.begins_with("--quality="):
			var named: String = argument.trim_prefix("--quality=").capitalize()
			var index: int = GameSettings.QUALITY_NAMES.find(named)
			if index != -1:
				WorldView.quality = index as GameSettings.Quality
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	if _view == "2d":
		ProjectSettings.set_setting(WorldView.SETTING, false)
	RunState.start_run(_seed)
	var level: Node = load(FLOOR_SCENE).instantiate()
	add_child(level)
	await get_tree().process_frame

	var plan: FloorPlan = level.get("_plan")
	var player: Node2D = level.get_node("Player")
	var places: Dictionary = {"entrance": player.global_position}
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		if room.lighting == FloorPlan.Lighting.LIT and not room.lights.is_empty():
			places["lit room"] = room.lights[0] + Vector2(0.0, 96.0)
			break
	places["extraction"] = plan.extraction_position

	print("place          mean ms   fps    worst ms")
	for label: String in places.keys():
		player.global_position = places[label]
		for i in SETTLE_FRAMES:
			await get_tree().process_frame
		var times: PackedFloat64Array = PackedFloat64Array()
		var last: int = Time.get_ticks_usec()
		for i in _frames:
			if _walk:
				# Three pixels a frame, about a walking pace, back and forth across two tiles.
				player.global_position = (
					places[label] + Vector2(pingpong(float(i) * 3.0, 64.0), 0.0)
				)
			await get_tree().process_frame
			var now: int = Time.get_ticks_usec()
			times.append(float(now - last) / 1000.0)
			last = now
		var total: float = 0.0
		var worst: float = 0.0
		for time in times:
			total += time
			worst = maxf(worst, time)
		var mean: float = total / float(times.size())
		print("%-12s  %7.2f  %6.0f  %7.2f" % [label, mean, 1000.0 / mean, worst])
	get_tree().quit(0)
