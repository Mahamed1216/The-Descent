extends Node
## Captures every room template on its own, twice: as art, and as it plays.
##
## A floor capture shows whatever the generator happened to place. A chamber has
## to be judged on its own against `art_reference/`: its shape, its niches, what
## stands in it and whether the room reads as the place it is meant to be. It also
## has to be judged under the darkness system, because a room that looks right
## fully lit can still be a flat grey box with a torch in it.
##
## So each template gets:
##   <id>_room   the whole cell, lights out and darkness off, to judge the art;
##   <id>_lit    a viewer standing at the focal point with a torch, everything
##               burning that the template places, and real darkness over it.
##
## Everything is built through [FloorBuilder.build_structure] and
## [FloorBuilder.build_lights], so a chamber is captured exactly as a floor builds
## it. Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_chambers.tscn -- --output-dir=<folder>

const CONFIGS: Array[String] = [
	"res://src/resources/dungeon/forgotten_catacombs.tres",
	"res://src/resources/dungeon/plague_warrens.tres",
	"res://src/resources/dungeon/spider_abyss.tres",
	"res://src/resources/dungeon/black_fortress.tres",
	"res://src/resources/dungeon/dragon_crypt.tres",
]

const PROFILE: String = "res://src/resources/vision/default_vision_profile.tres"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SHADOW_SCRIPT: String = "res://src/scenes/vision/shadow_overlay.gd"
const CARRIED_LIGHT: String = "res://src/resources/items/lights/pitch_torch.tres"

## The play view, and a wider one that fits a whole cell with its walls.
const VIEW_PLAY: Vector2i = Vector2i(960, 540)
const VIEW_ROOM: Vector2i = Vector2i(416, 320)

const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const SETTLE_FRAMES: int = 12

## Fixed, so a chamber's slabs and stains are the same in every capture.
const PLAN_SEED: int = 4_242

var _output_dir: String = "user://chamber_captures"
var _only: String = ""
var _viewport: SubViewport = null
var _world: Node2D = null
var _visibility: VisibilityController = null
var _viewer: Node2D = null
var _darkness: CanvasModulate = null
var _shadow: Node2D = null
var _camera: Camera2D = null
var _lights: Array[Torch] = []


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=")
	await _run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)

	for path in CONFIGS:
		if not ResourceLoader.exists(path):
			continue
		var config: FloorConfig = load(path) as FloorConfig
		var problems: PackedStringArray = config.describe_problems()
		if not problems.is_empty():
			print("%s: %s" % [path.get_file(), "\n  ".join(problems)])
		for template in config.room_templates:
			if _only != "" and String(template.id) != _only:
				continue
			await _capture_template(config, template)

	print("chambers written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _capture_template(config: FloorConfig, template: RoomDefinition) -> void:
	_build(config, template)

	# The art: the whole cell, nothing burning, nothing hidden.
	_viewport.size = VIEW_ROOM
	_darkness.color = Color.WHITE
	_shadow.visible = false
	_camera.position = Vector2(config.cell_size) * 0.5
	_set_lights(false)
	await _capture("%s_room" % template.id)

	# And as it plays: a body at the focal point with a torch, every light the
	# template places burning, and the real darkness over all of it.
	_viewport.size = VIEW_PLAY
	_darkness.color = Color.BLACK
	_shadow.visible = true
	_camera.position = _viewer.position
	_set_lights(true)
	await _capture("%s_lit" % template.id)

	_viewport.queue_free()
	_viewport = null


## One cell, built the way a floor builds it.
func _build(config: FloorConfig, template: RoomDefinition) -> void:
	_viewport = SubViewport.new()
	_viewport.size = VIEW_ROOM
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.canvas_item_default_texture_filter = (
		Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	)
	_viewport.snap_2d_transforms_to_pixel = true
	_viewport.snap_2d_vertices_to_pixel = true
	add_child(_viewport)

	_world = Node2D.new()
	_world.name = "World"
	_world.y_sort_enabled = true
	_viewport.add_child(_world)

	_visibility = VisibilityController.new()
	_visibility.vision_profile = load(PROFILE) as VisionProfile
	_visibility.track_explored = false
	_world.add_child(_visibility)

	_darkness = CanvasModulate.new()
	_darkness.color = Color.BLACK
	_world.add_child(_darkness)

	var geometry: Node2D = Node2D.new()
	geometry.name = "Geometry"
	geometry.y_sort_enabled = true
	_world.add_child(geometry)

	var plan: FloorPlan = _one_room(config, template)
	FloorBuilder.build_structure(plan, config, geometry, _visibility)

	_viewer = Node2D.new()
	_viewer.name = "Viewer"
	_viewer.position = template.resolve_focal_point(config.cell_size)
	_world.add_child(_viewer)
	_visibility.set_viewer(_viewer)

	_lights = FloorBuilder.build_lights(plan.rooms[0], config, geometry)
	var carried: Torch = load(TORCH_SCENE).instantiate()
	carried.radius = (load(CARRIED_LIGHT) as LightItem).light_radius
	carried.flicker = false
	_viewer.add_child(carried)
	_lights.append(carried)

	_shadow = Node2D.new()
	_shadow.set_script(load(SHADOW_SCRIPT))
	_world.add_child(_shadow)

	_camera = Camera2D.new()
	_world.add_child(_camera)
	_camera.make_current()


## A plan of exactly one room, lit, with every doorway the template allows.
func _one_room(config: FloorConfig, template: RoomDefinition) -> FloorPlan:
	var plan: FloorPlan = FloorPlan.new()
	plan.cell_size = config.cell_size
	plan.plan_seed = PLAN_SEED

	var room: FloorPlan.PlacedRoom = FloorPlan.PlacedRoom.new(Vector2i.ZERO)
	room.definition = template
	room.door_mask = _doors_for(template)
	room.lighting = FloorPlan.Lighting.LIT
	for point in template.light_points:
		room.lights.append(point)
	for point in template.sconce_points:
		room.sconces.append(point)

	plan.rooms = [room]
	plan.entrance_index = 0
	plan.extraction_index = 0
	return plan


## As many of the sides the template allows as it will ever open at once.
func _doors_for(template: RoomDefinition) -> int:
	var mask: int = 0
	var opened: int = 0
	for side in RoomSide.ORDER:
		if opened >= template.max_doors:
			break
		if RoomSide.has(template.allowed_doors, side):
			mask |= side
			opened += 1
	return mask


func _set_lights(burning: bool) -> void:
	for light in _lights:
		light.lit = burning


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	image.save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
