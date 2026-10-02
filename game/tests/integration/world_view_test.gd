extends GdUnitTestSuite
## The floor drawn in 3D: built from the floor it draws, holding to the darkness rule, and
## gone again with the floor, leaving the 2D world drawn as before.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"

var _level: Node2D = null


func before_test() -> void:
	WorldView.forced = 1
	RunState.reset()
	RunState.start_run(1234)
	_level = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_level)


func after_test() -> void:
	WorldView.forced = -1
	RunState.reset()


func _settle(frames: int = 3) -> void:
	for i in frames:
		await get_tree().process_frame


func _view() -> WorldView:
	return WorldView.find(_level)


func _built() -> FloorBuilder.Built:
	return _level.get("_built")


func test_the_floor_is_built_in_3d_and_the_2d_world_is_no_longer_drawn() -> void:
	await _settle()
	var view: WorldView = _view()
	assert_object(view).is_not_null()
	assert_int(view.get_node("Architecture").get_child_count()).is_greater(0)
	# Still there and still running, only left out of the picture.
	assert_int(_level.visibility_layer).is_equal(WorldView.HIDDEN_CANVAS_LAYER)
	assert_int(get_viewport().canvas_cull_mask & WorldView.HIDDEN_CANVAS_LAYER).is_equal(0)


func test_every_door_and_every_light_has_its_3d_self() -> void:
	await _settle()
	var view: WorldView = _view()
	var hung: Array[Door] = []
	for child in view.get_children():
		if child is DoorView:
			hung.append((child as DoorView).get_door())
	for door in _built().doors:
		assert_bool(hung.has(door)).is_true()
	for torch in _built().torches:
		assert_object(view.light_of(torch)).is_not_null()
	var player: Player = _level.get_node("Player")
	assert_object(view.light_of(player.get_torch())).is_not_null()


func test_no_3d_light_reaches_further_than_its_game_light_and_all_stop_at_walls() -> void:
	await _settle()
	var lights: int = 0
	for child in _view().get_children():
		var light: LightView = child as LightView
		if light == null:
			continue
		lights += 1
		# All it lights lies inside the game light's reach: a light burning over its candles
		# rather than where the game stands it reaches that much less far.
		var torch: Torch = light.get_torch()
		var moved: float = LightView.burns_over(torch).distance_to(torch.global_position)
		assert_float(light.omni_range).is_equal_approx(
			WorldSpace.metres(torch.radius - moved), 0.001
		)
		assert_float(light.omni_range).is_less_equal(WorldSpace.metres(torch.radius) + 0.001)
		assert_bool(light.shadow_enabled).is_true()
		assert_bool(light.visible).is_equal(light.get_torch().lit)
	assert_int(lights).is_greater(1)


func test_nothing_is_lit_but_what_the_game_lights() -> void:
	await _settle()
	var environment: Environment = (_view().get_node("Environment") as WorldEnvironment).environment
	assert_int(environment.background_mode).is_equal(Environment.BG_COLOR)
	assert_object(environment.background_color).is_equal(Color.BLACK)
	assert_float(environment.ambient_light_energy).is_equal(0.0)
	assert_object(environment.ambient_light_color).is_equal(Color.BLACK)
	assert_int(environment.reflected_light_source).is_equal(Environment.REFLECTION_SOURCE_DISABLED)
	# No sun, no fill: every light in the picture burns for a light of the game, or for the
	# viewer's own glow and dark sight.
	for light in _view().find_children("*", "Light3D", true, false):
		assert_bool(light is OmniLight3D).is_true()


func test_a_door_swings_with_the_door_it_stands_for() -> void:
	await _settle()
	var door: Door = _built().doors[0]
	var hung: DoorView = null
	for child in _view().get_children():
		if child is DoorView and (child as DoorView).get_door() == door:
			hung = child
	assert_bool(hung.is_settled()).is_true()
	door.closed = false
	await _settle()
	# Waited for rather than counted: the swing takes a quarter of a second however many
	# frames that is, and a fast machine draws forty frames in less.
	for frame in 2000:
		if hung.is_settled():
			break
		await get_tree().process_frame
	assert_bool(hung.is_settled()).is_true()
	assert_float(absf((hung.get_child(0) as Node3D).rotation.y)).is_greater(1.5)


func test_a_creature_hidden_by_the_dark_draws_nothing_in_3d() -> void:
	await _settle()
	# A room with nothing burning in it, and the player's own torch put out.
	var plan: FloorPlan = _level.get("_plan")
	var dark: Vector2 = Vector2.INF
	for room in plan.rooms:
		if room.lights.is_empty() and room.sconces.is_empty():
			dark = plan.cell_origin(room.cell) + Vector2(plan.cell_size) * 0.5
			break
	assert_bool(dark.is_finite()).is_true()
	var enemy: Enemy = _built().enemies[0]
	var player: Player = _level.get_node("Player")
	player.toggle_torch()
	enemy.global_position = dark
	player.global_position = dark + Vector2(0.0, 96.0)
	await _settle(6)
	assert_bool(enemy.visible).is_false()
	var card: CardView = _view().card_of(enemy)
	assert_object(card).is_not_null()
	assert_bool(card.visible).is_false()


func test_the_stairs_down_are_a_well_that_a_delver_walks_down() -> void:
	await _settle()
	var descent: DescentPoint = _built().descent
	assert_object(descent).is_not_null()
	# Built as steps, not stood up as a picture of them.
	assert_object(_view().card_of(descent)).is_null()
	var footprint: Rect2 = DescentPoint.footprint(descent.global_position)
	var top: float = _view().ground_at(
		footprint.get_center() + Vector2(0.0, footprint.size.y * 0.4)
	)
	var bottom: float = _view().ground_at(
		footprint.get_center() - Vector2(0.0, footprint.size.y * 0.4)
	)
	assert_float(top).is_less(0.0)
	assert_float(bottom).is_less(top)
	assert_float(_view().ground_at(footprint.end + Vector2(64.0, 64.0))).is_equal(0.0)

	var player: Player = _level.get_node("Player")
	player.global_position = footprint.get_center()
	await _settle()
	var card: CardView = _view().card_of(player)
	assert_float(card.global_position.y).is_less(0.0)


func test_the_floor_is_dressed_and_the_dressing_keeps_to_the_dark() -> void:
	await _settle()
	var dressing: DressingView = _view().get_node("Architecture/Dressing")
	assert_int(dressing.stain_count()).is_greater(0)
	# Masked like the floor: a stain in a room nobody can see is black on black.
	var material: ShaderMaterial = dressing.get_stain_material()
	assert_str(material.shader.code).contains("vision_at(world_position.xz)")


func test_characters_are_drawn_smoothly_and_everything_else_pixel_by_pixel() -> void:
	await _settle()
	var player: Player = _level.get_node("Player")
	var smooth: Array[CardView] = []
	for child in _view().get_children():
		var card: CardView = child as CardView
		if card == null:
			continue
		for layer in card.get_children():
			var quad: MeshInstance3D = layer as MeshInstance3D
			if quad == null or not quad.visible or quad.material_override == null:
				continue
			var shader: Shader = (quad.material_override as ShaderMaterial).shader
			if shader.resource_path == WorldMaterials.SMOOTH_CARD_SHADER:
				smooth.append(card)
	# The delver is a rendered figure in a rendered room: its model, or its detailed sheet
	# drawn smoothly without one. The doors and the urns are still pixel art and are still
	# drawn as pixels.
	var delver: CardView = _view().card_of(player)
	var modelled: bool = delver.get_children().any(
		func(child: Node) -> bool: return child is CharacterView
	)
	assert_bool(smooth.has(delver) or modelled).is_true()
	for card in smooth:
		var actor: Node2D = card.get_actor()
		(
			assert_bool(actor is Player or actor is Enemy)
			. override_failure_message("%s is drawn smoothly" % actor.name)
			. is_true()
		)


func test_the_camera_frames_the_player() -> void:
	await _settle()
	var player: Player = _level.get_node("Player")
	var middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var shown: Vector2 = WorldView.to_screen(_level, player.global_position)
	assert_vector(shown).is_equal_approx(middle, Vector2(2.0, 2.0))


func test_leaving_the_floor_draws_the_2d_world_again() -> void:
	await _settle()
	remove_child(_level)
	assert_int(get_viewport().canvas_cull_mask & WorldView.HIDDEN_CANVAS_LAYER).is_not_equal(0)
	assert_int(_level.visibility_layer & WorldView.HIDDEN_CANVAS_LAYER).is_equal(0)
	assert_bool(CardRecord.recording).is_false()
	add_child(_level)
