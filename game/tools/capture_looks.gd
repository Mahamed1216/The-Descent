extends Node
## Draws each class's body in its own colours and in a few looks, side by side, from in front:
## for judging each body's look mask by eye, which no test can (decision 0072).
##
## Run windowed, because a headless process renders nothing:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_looks.tscn -- --output-dir=<folder>

const CELL: Vector2i = Vector2i(220, 360)

## The looks each body is drawn in, after its own: cloth, leather, metal and skin choices.
const LOOKS: Array = [
	[1, 3, 4, 0],
	[3, 1, 2, 4],
	[5, 2, 1, 6],
]

## What each part is drawn in for the last picture of each row, which shows the mask itself.
const MASK_COLOURS: Array[Color] = [
	Color(0.9, 0.1, 0.1), Color(0.1, 0.8, 0.1), Color(0.15, 0.3, 1.0), Color(1.0, 0.9, 0.1)
]


## A character stood in for the one the game would draw, facing the camera, worn in a look.
class StandIn:
	extends Node2D

	var look: CharacterLook = CharacterLook.new()
	var velocity: Vector2 = Vector2.ZERO

	func get_facing_vector() -> Vector2:
		return Vector2.DOWN


var _output_dir: String = "user://look_captures"


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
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
	var bodies: Array = CharacterModels.BODIES.values()
	var sheet: Image = Image.create(
		CELL.x * (LOOKS.size() + 2), CELL.y * bodies.size(), false, Image.FORMAT_RGBA8
	)
	for row in bodies.size():
		for column in LOOKS.size() + 2:
			stand_in.look = CharacterLook.new()
			if column > 0 and column <= LOOKS.size():
				var choice: Array = LOOKS[column - 1]
				for part in CharacterLook.PARTS.size():
					stand_in.look.set_choice(CharacterLook.PARTS[part], choice[part])
			var view: CharacterView = CharacterView.new()
			world.add_child(view)
			if not view.show_as(bodies[row]):
				view.queue_free()
				continue
			view.update(0.2, stand_in, &"idle", Vector3.ZERO, Color.WHITE, false)
			if column > LOOKS.size():
				# The mask itself, each part a plain colour: cloth red, leather green, metal blue
				# and skin yellow.
				for part in CharacterLook.PARTS.size():
					view._body.set_instance_shader_parameter(
						StringName("look_%s" % CharacterLook.PARTS[part]), MASK_COLOURS[part]
					)
			await get_tree().process_frame
			await get_tree().process_frame
			var shot: Image = _middle_of(get_viewport().get_texture().get_image())
			shot.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(
				shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(column * CELL.x, row * CELL.y)
			)
			view.queue_free()
	var path: String = "%s/looks.png" % _output_dir
	sheet.save_png(path)
	print("wrote %s" % path)
	get_tree().quit(0)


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
	environment.environment.ambient_light_color = Color(0.16, 0.15, 0.14)
	world.add_child(environment)
	var torch: OmniLight3D = OmniLight3D.new()
	torch.light_color = Color(1.0, 0.82, 0.62)
	torch.light_energy = 5.0
	torch.omni_range = 9.0
	torch.position = Vector3(1.4, 2.4, 2.6)
	world.add_child(torch)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.light_energy = 0.4
	fill.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	world.add_child(fill)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	world.add_child(camera)
	camera.current = true
	camera.look_at_from_position(Vector3(0.0, 1.1, 4.6), Vector3(0.0, 0.9, 0.0))
