extends Node
## Draws one character's model through a draw or a cast, as the game plays it, at moments across
## it: for seeing a bow's full draw and a spell's release land where they should (decision 0072).
##
## Staged as `capture_cast` stages the cast. Run windowed, because a headless process renders
## nothing:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_clip.tscn -- --output-dir=<folder> --id=<character> \
##       --clip=<draw|cast> [--frames=10]

const CELL: Vector2i = Vector2i(220, 360)


## A character stood in for the one the game would draw: facing the camera, part way through.
class StandIn:
	extends Node2D

	var action_timing: float = -1.0
	var velocity: Vector2 = Vector2.ZERO

	func get_facing_vector() -> Vector2:
		return Vector2.DOWN


var _output_dir: String = "user://clip_captures"
var _id: StringName = &"player"
var _clip: StringName = &"cast"
var _frames: int = 10


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--id="):
			_id = StringName(argument.trim_prefix("--id="))
		elif argument.begins_with("--clip="):
			_clip = StringName(argument.trim_prefix("--clip="))
		elif argument.begins_with("--frames="):
			_frames = maxi(2, argument.trim_prefix("--frames=").to_int())
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(CELL)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	RenderingServer.global_shader_parameter_set(&"vision_mask_on", 0.0)
	var world: Node3D = Node3D.new()
	add_child(world)
	_stage(world)
	var stand_in: StandIn = StandIn.new()
	world.add_child(stand_in)
	var strip: Image = Image.create(CELL.x * _frames, CELL.y, false, Image.FORMAT_RGBA8)
	for index in _frames:
		var view: CharacterView = CharacterView.new()
		world.add_child(view)
		if not view.show_as(_id):
			push_error("no model for %s" % _id)
			get_tree().quit(1)
			return
		var share: float = float(index) / float(_frames - 1)
		var step: float = 1.0 / 60.0
		var at: float = 0.0
		while at <= share:
			stand_in.action_timing = at
			view.update(step, stand_in, _clip, Vector3.ZERO, Color.WHITE, false)
			at += step
		stand_in.action_timing = share
		view.update(0.0, stand_in, _clip, Vector3.ZERO, Color.WHITE, false)
		await get_tree().process_frame
		await get_tree().process_frame
		var shot: Image = _middle_of(get_viewport().get_texture().get_image())
		shot.convert(Image.FORMAT_RGBA8)
		strip.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(index * CELL.x, 0))
		view.queue_free()
	var path: String = "%s/%s_%s.png" % [_output_dir, _id, _clip]
	strip.save_png(path)
	print("wrote %s" % path)
	get_tree().quit(0)


## The middle of [param picture], cut to a cell's shape and size: the viewport is drawn at the
## game's own size, whatever the window's.
func _middle_of(picture: Image) -> Image:
	var size: Vector2i = picture.get_size()
	var wide: int = mini(size.x, int(size.y * float(CELL.x) / float(CELL.y)))
	var high: int = mini(size.y, int(wide * float(CELL.y) / float(CELL.x)))
	var cut: Image = picture.get_region(
		Rect2i((size.x - wide) / 2, (size.y - high) / 2, wide, high)
	)
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	return cut


func _stage(world: Node3D) -> void:
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.06, 0.055, 0.05)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.12, 0.11, 0.1)
	world.add_child(environment)
	var torch: OmniLight3D = OmniLight3D.new()
	torch.light_color = Color(1.0, 0.72, 0.48)
	torch.light_energy = 5.0
	torch.omni_range = 9.0
	torch.position = Vector3(1.6, 2.4, 2.2)
	world.add_child(torch)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	world.add_child(fill)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	world.add_child(camera)
	camera.current = true
	camera.look_at_from_position(Vector3(0.0, 1.1, 4.6), Vector3(0.0, 0.9, 0.0))
