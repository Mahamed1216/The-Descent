extends GdUnitTestSuite
## The lights and bodies of a lit world, wired together.
##
## Normal maps only work if every light stands above the floor at the height its
## falloff was made for and draws with the energy that texture gave up. A light left at
## the engine's default height of zero skims the floor and lights nothing that faces
## out of the screen at all, and a body the size of the player would be a black card
## in its own personal glow.

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SCONCE_SCENE: String = "res://src/scenes/vision/wall_sconce.tscn"
const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const WARRIOR: String = "res://src/resources/enemies/skeleton_warrior.tres"

var _root: Node2D


func before_test() -> void:
	RunState.reset()
	RunState.start_run(91)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	RunState.reset()


func _engine_light(torch: Node) -> PointLight2D:
	return torch.get_node("Light") as PointLight2D


func test_a_torch_stands_above_the_floor_it_lights() -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.radius = 300.0
	var light: PointLight2D = _engine_light(torch)

	assert_float(light.height).is_equal_approx(LightFalloff.height_for(300.0), 0.001)
	assert_object(light.texture).is_same(LightFalloff.texture(torch.core_ratio))
	# Still exactly the circle the game reveals.
	assert_float(light.texture_scale * float(light.texture.get_width())).is_equal_approx(
		600.0, 0.001
	)


func test_a_torch_draws_with_the_energy_its_texture_gave_up() -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	torch.flicker = false
	_root.add_child(torch)
	torch.energy = 1.2
	assert_float(_engine_light(torch).energy).is_equal_approx(LightFalloff.energy_for(1.2), 0.0001)
	# What the game reasons with is the torch's own energy, not the engine's.
	assert_float(torch.get_light_source().intensity).is_equal(1.2)


func test_a_flickering_torch_keeps_its_headroom() -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	for i in 5:
		await get_tree().process_frame
	var energy: float = _engine_light(torch).energy
	var steady: float = LightFalloff.energy_for(torch.energy)
	assert_float(energy).is_between(
		steady * (1.0 - torch.flicker_depth), steady * (1.0 + torch.flicker_depth)
	)


func test_a_sconce_stands_as_high_as_its_reach() -> void:
	var sconce: Torch = auto_free(load(SCONCE_SCENE).instantiate())
	_root.add_child(sconce)
	assert_float(_engine_light(sconce).height).is_equal_approx(
		LightFalloff.height_for(sconce.radius), 0.001
	)


func test_the_personal_glow_stands_above_the_body_it_keeps_readable() -> void:
	var controller: VisibilityController = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.personal_glow_radius = 48.0
	profile.dark_vision_radius = 120.0
	controller.vision_profile = profile
	_root.add_child(controller)

	var lights: Array[PointLight2D] = []
	for child in controller.get_children():
		if child is PointLight2D:
			lights.append(child)
	assert_int(lights.size()).is_equal(2)
	for light in lights:
		assert_float(light.height).is_greater(0.0)
		var radius: float = light.texture_scale * float(light.texture.get_width()) * 0.5
		assert_float(light.height).is_equal_approx(LightFalloff.height_for(radius), 0.001)


func test_a_character_with_a_sheet_stands_on_its_shadow() -> void:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	await get_tree().process_frame

	var visual: Node2D = player.get_node("Visual")
	assert_object(visual.get_node_or_null("Sheet")).is_not_null()
	var shadow: ContactShadow = visual.get_node_or_null("Shadow") as ContactShadow
	assert_object(shadow).is_not_null()
	# Drawn first, so the body stands on it rather than under it.
	assert_int(shadow.get_index()).is_less(visual.get_node("Sheet").get_index())
	assert_float(shadow.width).is_greater(0.0)


func test_a_hidden_creature_takes_its_shadow_with_it() -> void:
	# A shadow drawn apart from its creature would show where something stands in
	# the dark. It is a child of the creature, so concealing the one hides the other.
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(WARRIOR) as EnemyDefinition
	_root.add_child(enemy)
	await get_tree().process_frame

	var shadow: Node2D = enemy.get_node("Visual").get_node_or_null("Shadow") as Node2D
	(
		assert_object(shadow)
		. override_failure_message("a creature with a sheet has no shadow")
		. is_not_null()
	)
	assert_bool(shadow.is_visible_in_tree()).is_true()
	enemy.visible = false
	assert_bool(shadow.is_visible_in_tree()).is_false()


func test_a_shadow_is_wider_than_the_body_that_casts_it() -> void:
	var definition: EnemyDefinition = load(WARRIOR) as EnemyDefinition
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = definition
	_root.add_child(enemy)
	await get_tree().process_frame

	var shadow: ContactShadow = enemy.get_node("Visual").get_node_or_null("Shadow") as ContactShadow
	(
		assert_object(shadow)
		. override_failure_message("a creature with a sheet has no shadow")
		. is_not_null()
	)
	assert_float(shadow.width).is_equal(definition.silhouette_width * ContactShadow.SPREAD)
