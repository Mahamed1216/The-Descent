extends Node
## Lays a character's sheet out pose by pose, so it can be judged before it goes
## into the game.
##
## Two frames per character:
##   <id>_sheet   every pose of every drawn facing, on a plain ground, at three
##                times size, with nothing else on screen;
##   <id>_in_play the character standing in a lit room among the props and the
##                tiles it has to sit beside, under real darkness.
##
## The second one is the one that decides it. A character can look right on its
## own and still be unreadable at thirty two pixels in a torch's circle, which is
## where the game is actually played.
##
## A character with no sheet yet is reported and skipped, so this can be run at any
## point during the pass. Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_characters.tscn -- --output-dir=<folder> [--only=<id>]

const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const PROFILE: String = "res://src/resources/vision/default_vision_profile.tres"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SHADOW_SCRIPT: String = "res://src/scenes/vision/shadow_overlay.gd"
const PALETTE: String = "res://assets/palette/descent.tres"

## Everyone who gets a sheet: the player, and every creature the catacombs hold.
const CHARACTERS: Array[StringName] = [
	&"player",
	&"skeleton_rattler",
	&"skeleton_warrior",
	&"bone_hulk",
]

const VIEW: Vector2i = Vector2i(960, 540)
const ZOOM: int = 3
const SETTLE_FRAMES: int = 10

## Where the room capture stands the character, in the hall's own pixels.
const STANDING: Vector2 = Vector2(384.0, 336.0)

var _output_dir: String = "user://character_captures"
var _only: String = ""
var _viewport: SubViewport = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=")
	await _run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output_dir)
	var found: int = 0

	for id in CHARACTERS:
		if _only != "" and String(id) != _only:
			continue
		if CharacterArt.sheet_for(id) == null:
			print("%s: no sheet yet" % id)
			continue
		found += 1
		await _capture_sheet(id)
		await _capture_in_play(id)

	if found == 0:
		print("no character sheets found in %s" % CharacterArt.SHEET_DIR)
	print("characters written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


## Every pose of every drawn facing, side by side on a plain ground.
func _capture_sheet(id: StringName) -> void:
	var sheet: Texture2D = CharacterArt.sheet_for(id)
	var cell: Vector2i = CharacterFrames.cell_in(sheet.get_size())
	var columns: int = CharacterFrames.COLUMNS
	var rows: int = CharacterFrames.rows()

	_build_viewport(Vector2i(cell.x * columns, cell.y * rows) * ZOOM)
	var ground: ColorRect = ColorRect.new()
	ground.color = (load(PALETTE) as Palette).colors[3]
	ground.size = Vector2(_viewport.size)
	_viewport.add_child(ground)

	var art: TextureRect = TextureRect.new()
	art.texture = sheet
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.size = Vector2(sheet.get_size()) * float(ZOOM)
	_viewport.add_child(art)

	await _capture("%s_sheet" % id)


## The character standing in a lit room, among what it has to sit beside.
func _capture_in_play(id: StringName) -> void:
	_build_viewport(VIEW)

	var world: Node2D = Node2D.new()
	world.y_sort_enabled = true
	_viewport.add_child(world)

	var visibility: VisibilityController = VisibilityController.new()
	visibility.vision_profile = load(PROFILE) as VisionProfile
	visibility.track_explored = false
	world.add_child(visibility)

	var darkness: CanvasModulate = CanvasModulate.new()
	darkness.color = Color.BLACK
	world.add_child(darkness)

	var geometry: Node2D = Node2D.new()
	geometry.y_sort_enabled = true
	world.add_child(geometry)

	var config: FloorConfig = load(CONFIG) as FloorConfig
	var plan: FloorPlan = _one_room(config)
	FloorBuilder.build_structure(plan, config, geometry, visibility)
	FloorBuilder.build_lights(plan.rooms[0], config, geometry)

	var stand_in: Node2D = _stand_in(id)
	stand_in.position = STANDING
	world.add_child(stand_in)
	visibility.set_viewer(stand_in)

	var carried: Torch = load(TORCH_SCENE).instantiate()
	carried.radius = 148.0
	carried.flicker = false
	stand_in.add_child(carried)

	var shadow: Node2D = Node2D.new()
	shadow.set_script(load(SHADOW_SCRIPT))
	world.add_child(shadow)

	var camera: Camera2D = Camera2D.new()
	camera.position = STANDING
	world.add_child(camera)
	camera.make_current()

	await _capture("%s_in_play" % id)


## The character itself, walking east, which is the pose with the most to look at.
func _stand_in(id: StringName) -> Node2D:
	var body: Node2D = Node2D.new()
	body.name = "Character"
	var sprite: AnimatedSprite2D = CharacterArt.attach(body, id)
	if sprite != null:
		CharacterArt.play(sprite, &"walk", &"east")
	return body


## The hall, lit, with every prop it places.
func _one_room(config: FloorConfig) -> FloorPlan:
	var template: RoomDefinition = config.room_templates[0]
	for candidate in config.room_templates:
		if candidate.id == &"catacomb_hall":
			template = candidate

	var room: FloorPlan.PlacedRoom = FloorPlan.PlacedRoom.new(Vector2i.ZERO)
	room.definition = template
	room.lighting = FloorPlan.Lighting.LIT
	for point in template.light_points:
		room.lights.append(point)

	var plan: FloorPlan = FloorPlan.new()
	plan.cell_size = config.cell_size
	plan.plan_seed = 909
	plan.rooms = [room]
	return plan


func _build_viewport(size: Vector2i) -> void:
	if _viewport != null:
		_viewport.queue_free()
	_viewport = SubViewport.new()
	_viewport.size = size
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.canvas_item_default_texture_filter = (
		Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	)
	_viewport.snap_2d_transforms_to_pixel = true
	_viewport.snap_2d_vertices_to_pixel = true
	add_child(_viewport)


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_viewport.get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
