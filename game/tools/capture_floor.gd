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
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## How much of the fitted zoom the overview actually uses, so the outermost wall
## is inside the picture rather than on its edge.
const OVERVIEW_MARGIN: float = 0.94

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
	# A layout is judged from above, whole, and only the 2D camera zooms out to show it.
	# The 3D view has captures of its own in `capture_world3d`.
	WorldView.forced = 0

	RunState.start_run(_seed)
	_floor = load(FLOOR_SCENE).instantiate()
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame

	var plan: FloorPlan = _floor.get("_plan")
	var player: Node2D = _floor.get_node("Player")
	print(plan.describe())

	# The floor hands the player their torch, so this is what a run really looks
	# like. This tool used to build its own and captured a torchless entrance as
	# "how a run actually begins", which is exactly how nobody noticed the real
	# game gave the player no light at all.
	var torch: Torch = (player as Player).get_torch()

	torch.lit = false
	await _capture("01_entrance_dark")

	torch.lit = true
	await _capture("02_entrance_lit")

	# A lit room with its torch out, so the dark corners the validator guarantees
	# can be looked at rather than only measured.
	var lit_room: int = _find_room(plan, FloorPlan.Lighting.LIT, false)
	if lit_room != -1:
		player.global_position = plan.rooms[lit_room].lights[0]
		torch.lit = false
		await _capture("03_lit_room_dark_corners")
		torch.lit = true

	# A corridor sconce. New, and a sconce drawn inside a wall or not drawn at
	# all would pass every assertion in the suite.
	var sconce_room: int = _find_room(plan, FloorPlan.Lighting.DARK, true)
	if sconce_room != -1:
		player.global_position = plan.rooms[sconce_room].sconces[0] + Vector2(0.0, 80.0)
		torch.lit = false
		await _capture("04_corridor_sconce")
		torch.lit = true

	# The extraction chamber.
	player.global_position = plan.extraction_position
	await _capture("05_extraction")

	# The tallest prop that stands in the way, with the player first behind it and
	# then in front. Sorting by height is right or wrong only to an eye: every node
	# can carry the right flags and a statue still be drawn over a face.
	var prop: Dictionary = _tallest_blocking_prop(plan)
	if not prop.is_empty():
		var anchor: Vector2 = prop["anchor"]
		var depth: float = prop["footprint"].size.y
		player.global_position = anchor - Vector2(0.0, depth + 8.0)
		await _capture("07_behind_a_prop")
		player.global_position = anchor + Vector2(0.0, 36.0)
		await _capture("08_in_front_of_a_prop")

	# The whole floor, lit and pulled back, so the layout can be judged.
	_floor.get_node("Darkness").color = Color(1, 1, 1, 1)
	_floor.get_node("ShadowOverlay").visible = false
	var camera: Camera2D = _floor.get_node("Camera")
	var bounds: Rect2 = _floor_bounds(plan)
	# Worked out from the floor rather than fixed, because the room count is a
	# config value now: a zoom tuned for twelve rooms cropped a forty eight room
	# floor and the picture that is supposed to show the layout showed part of it.
	var viewport: Vector2 = Vector2(get_viewport().get_visible_rect().size)
	var fit: float = minf(viewport.x / bounds.size.x, viewport.y / bounds.size.y)
	camera.zoom = Vector2(fit, fit) * OVERVIEW_MARGIN
	_floor.set_process(false)
	camera.global_position = bounds.get_center()
	await _capture("06_layout_overview")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## Every cell the floor occupies, in world pixels.
func _floor_bounds(plan: FloorPlan) -> Rect2:
	var bounds: Rect2 = Rect2(plan.cell_origin(plan.rooms[0].cell), Vector2(plan.cell_size))
	for room in plan.rooms:
		bounds = bounds.merge(Rect2(plan.cell_origin(room.cell), Vector2(plan.cell_size)))
	return bounds


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)


## The world anchor and world footprint of the tallest blocking prop on the floor,
## or nothing if no prop blocks.
func _tallest_blocking_prop(plan: FloorPlan) -> Dictionary:
	var best: Dictionary = {}
	var tallest: int = 0
	for room in plan.rooms:
		for placement in room.definition.prop_points:
			var height: int = PropPainter.region_of(placement.definition.id).size.y
			if not placement.definition.blocks_movement() or height <= tallest:
				continue
			tallest = height
			var origin: Vector2 = plan.cell_origin(room.cell)
			var footprint: Rect2 = placement.footprint()
			best = {
				"anchor": origin + placement.position,
				"footprint": Rect2(origin + footprint.position, footprint.size),
			}
	return best


## First room matching a lighting style, or -1.
##
## [param needs_sconce] narrows it to a room that actually has a burning sconce,
## which only corridors do and only some of the time.
func _find_room(plan: FloorPlan, lighting: int, needs_sconce: bool) -> int:
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		if needs_sconce:
			if not room.sconces.is_empty():
				return index
			continue
		if room.lighting == lighting and not room.lights.is_empty():
			return index
	return -1
