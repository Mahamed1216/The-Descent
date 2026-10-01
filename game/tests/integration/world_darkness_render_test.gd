extends GdUnitTestSuite
## Darkness in the 3D picture, measured on screen.
##
## Everything the 3D view is told can be right while the picture is still wrong, so these
## render it and read the pixels back. The first proves the mask on its own: floor it says
## the player cannot see is black under a light bright enough to see anything by. The
## second proves it on a real floor: a lit room behind a shut door is black on screen until
## the door opens.
##
## They need a window: a headless run draws nothing and reads back nothing.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

## How far from a door the player stands, and how far past it the far room is read, in
## pixels.
const STAND_OFF: float = 150.0
const BEYOND: float = 128.0


func after_test() -> void:
	WorldView.forced = -1
	RunState.reset()
	RenderingServer.global_shader_parameter_set(VisionMask.ON_PARAMETER, 0.0)


func _settle(frames: int = 4) -> void:
	for i in frames:
		await get_tree().process_frame


func _luminance(image: Image, area: Rect2i) -> Array[float]:
	var found: Array[float] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			found.append(image.get_pixel(x, y).get_luminance())
	return found


func test_floor_the_mask_hides_is_black_under_a_bright_light() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var viewport: SubViewport = auto_free(SubViewport.new())
	viewport.size = Vector2i(128, 128)
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)

	# Four metres of floor seen from straight above, lit hard from above its middle.
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	floor_mesh.mesh = ViewMeshes.ground([Rect2(0.0, 0.0, 128.0, 128.0)])
	floor_mesh.material_override = WorldMaterials.surface(&"flagstone")
	viewport.add_child(floor_mesh)
	var light: OmniLight3D = OmniLight3D.new()
	light.position = Vector3(2.0, 2.0, 2.0)
	light.omni_range = 12.0
	light.light_energy = 6.0
	viewport.add_child(light)
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.0
	camera.position = Vector3(2.0, 10.0, 2.0)
	camera.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	viewport.add_child(camera)
	camera.current = true

	# The player sees the western half of it and nothing of the eastern.
	var seen: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	seen.fill(Color.BLACK)
	seen.fill_rect(Rect2i(0, 0, 8, 16), Color(1.0, 1.0, 0.0))
	RenderingServer.global_shader_parameter_set(
		VisionMask.MASK_PARAMETER, ImageTexture.create_from_image(seen)
	)
	RenderingServer.global_shader_parameter_set(
		VisionMask.RECT_PARAMETER, Vector4(0.0, 0.0, 4.0, 4.0)
	)
	RenderingServer.global_shader_parameter_set(VisionMask.ON_PARAMETER, 1.0)
	await _settle(6)

	var image: Image = viewport.get_texture().get_image()
	var hidden: Array[float] = _luminance(image, Rect2i(76, 8, 44, 112))
	for value in hidden:
		assert_float(value).is_less(0.002)
	var lit: Array[float] = _luminance(image, Rect2i(8, 8, 44, 112))
	var total: float = 0.0
	for value in lit:
		total += value
	assert_float(total / float(lit.size())).is_greater(0.05)


func test_a_lit_room_behind_a_shut_door_is_black_until_it_opens() -> void:
	if DisplayServer.get_name() == "headless":
		return
	WorldView.forced = 1
	RunState.reset()
	RunState.start_run(1234)
	var level: Node2D = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(level)
	await _settle()

	var plan: FloorPlan = level.get("_plan")
	var built: FloorBuilder.Built = level.get("_built")
	var player: Player = level.get_node("Player")
	var checked: bool = false
	for index in plan.doors.size():
		var opening: FloorPlan.Doorway = plan.doors[index]
		if opening.locked or plan.rooms[opening.room_b].lights.is_empty():
			continue
		var door: Door = built.doors[index]
		var into_far: Vector2 = Vector2(RoomSide.offset(opening.side_from_a))
		player.global_position = door.global_position - into_far * STAND_OFF
		await _settle(12)
		var beyond: Vector2 = door.global_position + into_far * BEYOND
		var shut: float = _brightness_at(level, beyond)
		door.closed = false
		await _settle(20)
		var open: float = _brightness_at(level, beyond)
		(
			assert_float(shut)
			. override_failure_message("the lit room showed through a shut door: %f" % shut)
			. is_less(0.001)
		)
		assert_float(open).is_greater(shut + 0.001)
		checked = true
		break
	assert_bool(checked).is_true()


## The mean brightness of the screen round where [param point] on the floor shows.
func _brightness_at(level: Node, point: Vector2) -> float:
	var screen: Vector2 = WorldView.to_screen(level, point)
	var image: Image = get_viewport().get_texture().get_image()
	var scale: float = float(image.get_width()) / get_viewport().get_visible_rect().size.x
	var centre: Vector2i = Vector2i((screen * scale).round())
	var values: Array[float] = _luminance(
		image,
		Rect2i(centre - Vector2i(6, 6), Vector2i(13, 13)).intersection(
			Rect2i(Vector2i.ZERO, image.get_size())
		)
	)
	var total: float = 0.0
	for value in values:
		total += value
	return total / float(maxi(1, values.size()))
