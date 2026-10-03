extends Node
## Captures each deep biome's own rooms in 3D, as they are built on a real floor of the
## biome: the player stood in the middle of the room, and a light hung over it so the whole
## room can be judged at once. The light is the capture's, not the game's: in play a room is
## only as lit as its own fires and the player's torch make it.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_rooms_3d.tscn -- --output-dir=<folder> --seed=1234

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const SETTLE_FRAMES: int = 30
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

## How far the capture's own light reaches, in pixels: across a whole room.
const SHOW_LIGHT: float = 560.0

## The first floor of each deep biome.
const FLOORS: Array[int] = [4, 7, 10, 13, 16, 19]

var _output_dir: String = "user://rooms_3d"
var _seed: int = 1234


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
	var catacombs: Dictionary = {}
	for template in (
		(load("res://src/resources/dungeon/forgotten_catacombs.tres") as FloorConfig).room_templates
	):
		catacombs[template.id] = true
	for depth in FLOORS:
		await _capture_floor(depth, catacombs)
	get_tree().quit(0)


func _capture_floor(depth: int, catacombs: Dictionary) -> void:
	RunState.reset()
	RunState.start_run(_seed)
	for floor in depth - 1:
		RunState.descend()
	var level: Node = load(FLOOR_SCENE).instantiate()
	add_child(level)
	await _settle()
	var player: Player = level.get_node("Player")
	var plan: FloorPlan = level.get("_plan")
	var built: FloorBuilder.Built = level.get("_built")
	var config: FloorConfig = level.get("config")
	# Until the biome's name has faded from across the screen.
	await get_tree().create_timer(RunHud.BANNER_SECONDS + 0.5).timeout
	# The floor's own creatures are left out: these are pictures of the rooms.
	for enemy: Variant in built.enemies:
		if is_instance_valid(enemy):
			(enemy as Node).queue_free()
	var done: Dictionary = {}
	for room in plan.rooms:
		var id: StringName = room.definition.id
		if catacombs.has(id) or done.has(id):
			continue
		done[id] = true
		var middle: Vector2 = plan.cell_origin(room.cell) + Vector2(plan.cell_size) * 0.5
		player.global_position = middle + Vector2(0.0, 150.0)
		player.facing = Facing.from_vector(Vector2.UP, player.facing)
		var light: Torch = FireLight.kindle(player.get_parent(), SHOW_LIGHT, Color(1.0, 0.85, 0.7))
		light.global_position = middle
		await _settle()
		await _capture("%s_%s" % [config.biome_name.to_snake_case(), id])
		light.queue_free()
		await get_tree().process_frame
	level.queue_free()
	await _settle()


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
