extends Node
## Style prototype: one catacomb room at 480x270 in the painted tileset, lit and
## concealed by the real darkness system.
##
## Exists to answer two questions before any art is produced at volume. Does the
## painted style read like `art_reference/` once torchlight and darkness are laid
## over it? And do walls drawn inside their own light occluders still receive
## light, or does every wall face render black?
##
## The second was answered here. With occluder culling off every wall rendered
## black, and the darkness overlay blacked out every wall besides. Both are fixed
## in `src/`: culled occluders in [WallGeometry], and [WallReveal] for the overlay.
## `--probe` repeats the light leak measurement behind the first fix, and
## `--cull=disabled` puts the old occluders back for comparison.
##
## The world scale, wall thickness, tile layout and tile renderer are all the
## game's own, so a change that looks wrong here looks wrong on a real floor.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/art/prototype_room.tscn -- --output-dir=<folder> \
##       [--cull=disabled|clockwise|counter] [--no-overlay] [--probe]

const PALETTE: String = "res://assets/palette/descent.tres"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SHADOW_SCRIPT: String = "res://src/scenes/vision/shadow_overlay.gd"
const PROFILE: String = "res://src/resources/vision/default_vision_profile.tres"
const EYE: String = "res://src/resources/items/organs/eye_of_cthulhu.tres"
const CONFIG: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const CARRIED_LIGHT: String = "res://src/resources/items/lights/pitch_torch.tres"

const VIEW: Vector2i = Vector2i(960, 540)
const CELL: Vector2i = Vector2i(768, 576)
const WALL: int = 64
const DOOR: int = 128
const SETTLE_FRAMES: int = 16
const TILE_SEED: int = 1_000_003

## Frames all of room A and the doorway into room B.
const CAMERA: Vector2 = Vector2(464, 270)

var _output_dir: String = "user://prototype_captures"
## Occluder culling to force, or -1 to keep what [WallGeometry] builds.
var _cull: int = -1
var _overlay: bool = true
var _probe: bool = false
var _viewport: SubViewport = null
var _world: Node2D = null
var _visibility: VisibilityController = null
var _player: Node2D = null
var _carried: Torch = null
var _sconce: Torch = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument == "--cull=disabled":
			_cull = OccluderPolygon2D.CULL_DISABLED
		elif argument == "--cull=clockwise":
			_cull = OccluderPolygon2D.CULL_CLOCKWISE
		elif argument == "--cull=counter":
			_cull = OccluderPolygon2D.CULL_COUNTER_CLOCKWISE
		elif argument == "--no-overlay":
			_overlay = false
		elif argument == "--probe":
			_probe = true
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_output_dir)
	_build_viewport()
	_build_level()

	if _probe:
		await _probe_leaks()
		get_tree().quit(0)
		return

	await _capture("01_torch_and_sconce")

	_carried.lit = false
	await _capture("02_sconce_only")

	_sconce.lit = false
	await _capture("03_no_light")

	var eye: OrganItem = load(EYE) as OrganItem
	_visibility.apply_vision_profile(OrganEffects.compose(_visibility.vision_profile, eye))
	await _capture("04_dark_vision")

	print("captures written to %s" % ProjectSettings.globalize_path(_output_dir))
	get_tree().quit(0)


func _build_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = VIEW
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.canvas_item_default_texture_filter = (
		Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	)
	_viewport.snap_2d_transforms_to_pixel = true
	_viewport.snap_2d_vertices_to_pixel = true
	add_child(_viewport)

	_world = Node2D.new()
	_world.name = "World"
	_viewport.add_child(_world)


func _build_level() -> void:
	_visibility = VisibilityController.new()
	_visibility.vision_profile = load(PROFILE) as VisionProfile
	_world.add_child(_visibility)

	var darkness: CanvasModulate = CanvasModulate.new()
	darkness.color = Color.BLACK
	_world.add_child(darkness)

	var geometry: Node2D = Node2D.new()
	geometry.name = "Geometry"
	_world.add_child(geometry)

	# Room A is lit and holds the player. Room B, through the east doorway, is
	# unlit and holds a creature that must not be drawn.
	var rects: Array[Rect2] = []
	var floors: Array[Rect2] = []
	_add_room(rects, floors, Vector2.ZERO, RoomSide.Side.EAST)
	_add_room(rects, floors, Vector2(CELL.x, 0), RoomSide.Side.WEST)
	# A pillar, to see a wall face in the middle of a room and the shadow it casts.
	rects.append(Rect2(256, 224, 64, 64))
	# The passage through both walls needs floor.
	floors.append(Rect2(CELL.x - WALL, (CELL.y - DOOR) * 0.5, WALL * 2, DOOR))

	# The same layout and renderer a generated floor uses, so this room cannot
	# drift from what the game draws.
	FloorTiles.build(TileLayout.build(rects, floors, TILE_SEED), geometry)
	WallGeometry.build(geometry, rects, _visibility)
	for child in geometry.get_children():
		if child is LightOccluder2D and _cull != -1:
			(child as LightOccluder2D).occluder.cull_mode = _cull

	_sconce = _add_torch(geometry, Vector2(176, WALL + 4), _config().sconce_radius, 1.0)
	_flame(Vector2(176, 40), _sconce)
	_player = _stand_in(Vector2(472, 392), false)
	_carried = _add_torch(geometry, _player.position, _carried_radius(), 1.15)
	_stand_in(Vector2(CELL.x + 272, 300), true)
	_urn(Vector2(WALL + 28, CELL.y - WALL - 24))

	if _overlay:
		var shadow: Node2D = Node2D.new()
		shadow.set_script(load(SHADOW_SCRIPT))
		_world.add_child(shadow)

	var camera: Camera2D = Camera2D.new()
	camera.position = CAMERA
	_world.add_child(camera)
	camera.make_current()

	_visibility.set_viewer(_player)


func _add_room(rects: Array[Rect2], floors: Array[Rect2], origin: Vector2, doors: int) -> void:
	for wall in RoomGeometry.perimeter_walls(doors, CELL, WALL, DOOR):
		rects.append(Rect2(origin + wall.position, wall.size))
	var interior: Rect2 = RoomGeometry.interior(CELL, WALL)
	floors.append(Rect2(origin + interior.position, interior.size))


func _add_torch(parent: Node2D, at: Vector2, radius: float, energy: float) -> Torch:
	var torch: Torch = load(TORCH_SCENE).instantiate()
	torch.radius = radius
	torch.energy = energy
	torch.flicker = false
	parent.add_child(torch)
	torch.global_position = at
	return torch


## A placeholder figure at character scale, only so the proportions of the room
## can be judged. Not character art: characters come from the sprite pipeline.
func _stand_in(at: Vector2, creature: bool) -> Node2D:
	var body: Node2D = Node2D.new()
	body.position = at
	body.draw.connect(_draw_stand_in.bind(body, creature))
	_world.add_child(body)
	if creature:
		var concealable: Concealable = Concealable.new()
		concealable.sample_radius = 24.0
		body.add_child(concealable)
	return body


func _draw_stand_in(body: Node2D, creature: bool) -> void:
	var palette: Palette = load(PALETTE) as Palette
	var outline: Color = palette.darkest()
	var main: Color = (
		palette.nearest(Color("#cfac8f")) if creature else palette.nearest(Color("#333843"))
	)
	var trim: Color = (
		palette.nearest(Color("#e6e6db")) if creature else palette.nearest(Color("#878586"))
	)
	body.draw_rect(Rect2(-14, -60, 28, 60), outline)
	body.draw_rect(Rect2(-12, -58, 24, 56), main)
	body.draw_rect(Rect2(-8, -56, 16, 16), trim)
	body.draw_rect(Rect2(14, -36, 4, 32), palette.nearest(Color("#878586")))


## A bracket and flame on the wall face above the sconce's light. Unshaded, since a
## flame is the light rather than something lit by it, and hidden with [param torch]
## out, since an unshaded sprite ignores darkness entirely. A stand-in until the
## interactables are restyled.
func _flame(at: Vector2, torch: Torch) -> void:
	var palette: Palette = load(PALETTE) as Palette
	var flame: Node2D = Node2D.new()
	flame.position = at
	flame.z_index = -9
	var material: CanvasItemMaterial = CanvasItemMaterial.new()
	material.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	flame.material = material
	flame.draw.connect(
		func() -> void:
			flame.draw_rect(Rect2(-4, 0, 8, 12), palette.darkest())
			flame.draw_rect(Rect2(-2, 2, 4, 8), palette.nearest(Color("#5b4426")))
			flame.draw_rect(Rect2(-4, -12, 8, 12), palette.nearest(Color("#cb7e41")))
			flame.draw_rect(Rect2(-2, -16, 4, 14), palette.nearest(Color("#e1a752")))
			flame.draw_rect(Rect2(-2, -8, 4, 6), palette.nearest(Color("#eed5a0")))
	)
	_world.add_child(flame)
	torch.lit_changed.connect(func(lit: bool) -> void: flame.visible = lit)


func _urn(at: Vector2) -> void:
	var urn: Node2D = Node2D.new()
	urn.position = at
	urn.draw.connect(
		func() -> void:
			var palette: Palette = load(PALETTE) as Palette
			urn.draw_rect(Rect2(-12, -28, 24, 28), palette.darkest())
			urn.draw_rect(Rect2(-10, -26, 20, 24), palette.nearest(Color("#8b5337")))
	)
	_world.add_child(urn)
	var concealable: Concealable = Concealable.new()
	concealable.sample_radius = 24.0
	urn.add_child(concealable)


func _config() -> FloorConfig:
	return load(CONFIG) as FloorConfig


func _carried_radius() -> float:
	return (load(CARRIED_LIGHT) as LightItem).light_radius


func _capture(label: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	image.save_png("%s/%s.png" % [_output_dir, label])
	image.resize(VIEW.x * 3, VIEW.y * 3, Image.INTERPOLATE_NEAREST)
	image.save_png("%s/%s_x3.png" % [_output_dir, label])
	print("captured %s" % label)


## Whether light crosses a wall. A strong light hard against the shared wall in
## room B, every other light out, and the brightness read back on both sides.
func _probe_leaks() -> void:
	_carried.lit = false
	_sconce.lit = false
	var probe: Torch = _add_torch(_world, Vector2(CELL.x + WALL + 16, 120), 464.0, 1.15)
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = _viewport.get_texture().get_image()
	var top_left: Vector2 = CAMERA - Vector2(VIEW) * 0.5
	var samples: Dictionary = {
		"room A floor behind both walls": Vector2(672, 120),
		"room A east wall (other side)": Vector2(736, 120),
		"room B west wall (light side)": Vector2(800, 120),
		"room B floor next to light": Vector2(CELL.x + WALL + 48, 120),
	}
	for label: String in samples.keys():
		var at: Vector2i = Vector2i(samples[label] - top_left)
		var pixel: Color = image.get_pixelv(at)
		print("probe %-34s luminance %.3f" % [label, Palette.luminance(pixel)])
	probe.queue_free()
