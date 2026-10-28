extends Node
## Draws each of the cast that has a model in every pose it is animated in, from the camera
## the floor is seen from and from in front, holding what it holds: one sheet per character,
## for reviewing the models, their clips and their grips without playing to each pose.
##
## Lit by one torch-coloured light, with no darkness: this is for looking at the models, and
## the floor's own captures (`capture_world3d`) are what show them kept dark.
##
## Run windowed, because a headless process renders nothing:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_cast.tscn -- --output-dir=<folder> [--id=<character>]

## What each pose is drawn at: how far through the swing for an attack, and otherwise how
## many seconds into it. A guarded attack is the attack struck from behind a raised shield.
const MOMENTS: Array = [
	[&"idle", 0.5],
	[&"walk", 0.2],
	[&"attack", 0.12],
	[&"attack", 0.25],
	[&"block", 1.0],
	[&"guarded", 0.25],
	[&"hit", 0.35],
	[&"death", 4.0],
]

## How big each picture is, in pixels.
const CELL: Vector2i = Vector2i(420, 520)


## A character stood in for the 2D one the game would draw it from: which way it faces, how
## fast it moves, how far through a swing it is and what it carries.
class StandIn:
	extends Node2D

	var velocity: Vector2 = Vector2.ZERO
	var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)
	var weapon: ItemDefinition = null
	var shield: ItemDefinition = null
	var light_item: LightItem = null
	var facing: Vector2 = Vector2.DOWN
	var guarding: bool = false

	func get_facing_vector() -> Vector2:
		return facing

	func is_carrying_torch() -> bool:
		return light_item != null

	func is_guarding() -> bool:
		return guarding


var _output_dir: String = "user://cast_captures"
var _only: StringName = &""
var _world: Node3D = null
var _camera: Camera3D = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
		elif argument.begins_with("--id="):
			_only = StringName(argument.trim_prefix("--id="))
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_size(CELL)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	RenderingServer.global_shader_parameter_set(&"vision_mask_on", 0.0)
	_world = Node3D.new()
	add_child(_world)
	_stage()
	for id: StringName in CharacterModels.HEIGHTS.keys():
		if (_only == &"" or _only == id) and CharacterModels.has_model(id):
			await _sheet_of(id)
	get_tree().quit(0)


## The light, the floor and the camera every character is drawn with.
func _stage() -> void:
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0.06, 0.055, 0.05)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.12, 0.11, 0.1)
	_world.add_child(environment)
	var torch: OmniLight3D = OmniLight3D.new()
	torch.light_color = Color(1.0, 0.72, 0.48)
	torch.light_energy = 5.0
	torch.omni_range = 9.0
	torch.position = Vector3(1.6, 2.4, 2.2)
	_world.add_child(torch)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.light_energy = 0.35
	fill.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	_world.add_child(fill)
	var floor: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(8.0, 8.0)
	floor.mesh = plane
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_color = Color(0.3, 0.28, 0.26)
	floor.material_override = stone
	_world.add_child(floor)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_world.add_child(_camera)
	_camera.current = true


## One sheet for [param id]: a row from the floor's camera and a row from in front.
func _sheet_of(id: StringName) -> void:
	var stand_in: StandIn = StandIn.new()
	_world.add_child(stand_in)
	_equip(stand_in, id)
	# Framed by how tall it is drawn, with room above, and never so close that a long, low
	# beast (a spider, the salamander) runs out of the sides.
	var tall: float = maxf(float(CharacterModels.HEIGHTS.get(id, 1.8)) * 1.25, 0.9)
	var pictures: Array[Image] = []
	for view in 2:
		for moment: Array in MOMENTS:
			var view_node: CharacterView = CharacterView.new()
			_world.add_child(view_node)
			if not view_node.show_as(id):
				view_node.queue_free()
				continue
			_pose(view_node, stand_in, moment[0], moment[1])
			_frame(view, tall)
			await get_tree().process_frame
			await get_tree().process_frame
			pictures.append(_middle_of(get_viewport().get_texture().get_image()))
			view_node.queue_free()
	stand_in.queue_free()
	var sheet: Image = Image.create(CELL.x * MOMENTS.size(), CELL.y * 2, false, Image.FORMAT_RGBA8)
	for index in pictures.size():
		var picture: Image = pictures[index]
		picture.convert(Image.FORMAT_RGBA8)
		var at: Vector2i = Vector2i(index % MOMENTS.size(), index / MOMENTS.size()) * CELL
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), at)
	var path: String = "%s/%s.png" % [_output_dir, id]
	sheet.save_png(path)
	print("%s: %d pictures" % [path, pictures.size()])


## Gives the player a sword and a torch, and a creature only what it always carries.
func _equip(stand_in: StandIn, id: StringName) -> void:
	if id != &"player":
		return
	stand_in.weapon = _item("weapons/iron_sword")
	stand_in.light_item = _item("lights/pitch_torch") as LightItem


## Plays [param view] into [param pose] at [param moment], a frame at a time as the game
## would. A block and a guarded attack are drawn behind the grave shield, which takes the
## torch's hand.
func _pose(view: CharacterView, stand_in: StandIn, pose: StringName, moment: float) -> void:
	var guarded: bool = pose == &"guarded"
	var shielded: bool = (pose == &"block" or guarded) and view.get_id() == &"player"
	stand_in.shield = _item("shields/grave_shield") if shielded else null
	stand_in.guarding = shielded
	if guarded:
		pose = &"attack"
	stand_in.velocity = Vector2(0.0, 116.0) if pose == &"walk" else Vector2.ZERO
	var step: float = 1.0 / 60.0
	if pose == &"attack":
		# A swing a second long, its blow landing between two and three tenths of the way.
		var until: float = moment
		var at: float = 0.0
		while at <= until:
			stand_in.swing_timing = Vector3(at, 0.2, 0.3)
			view.update(step, stand_in, pose, Vector3.ZERO, Color.WHITE, false)
			at += step
		stand_in.swing_timing = Vector3(-1.0, 0.0, 0.0)
		return
	var time: float = 0.0
	while time <= moment:
		view.update(step, stand_in, pose, Vector3.ZERO, Color.WHITE, false)
		time += step


## Points the camera at a character [param tall] metres high: from the floor's camera for
## view nought, from in front for view one.
func _frame(view: int, tall: float) -> void:
	var middle: Vector3 = Vector3(0.0, tall * 0.5, 0.0)
	var away: float = tall * 2.2
	if view == 0:
		var pitch: float = ViewCamera.pitch()
		_camera.position = middle + Vector3(0.0, sin(pitch), cos(pitch)) * away
	else:
		_camera.position = middle + Vector3(0.0, 0.1, 1.0) * away
	_camera.look_at(middle)


## The item kept at [param path] under the items folder, read from its file: the review needs
## no profile or catalogue.
func _item(path: String) -> ItemDefinition:
	return load("res://src/resources/items/%s.tres" % path) as ItemDefinition


## The middle of [param picture], cut to a cell's shape and scaled to its size, whatever size
## the window was given.
func _middle_of(picture: Image) -> Image:
	var size: Vector2i = picture.get_size()
	var wide: int = mini(size.x, int(size.y * float(CELL.x) / float(CELL.y)))
	var high: int = mini(size.y, int(wide * float(CELL.y) / float(CELL.x)))
	var cut: Image = picture.get_region(
		Rect2i((size.x - wide) / 2, (size.y - high) / 2, wide, high)
	)
	cut.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
	return cut
