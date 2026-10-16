extends GdUnitTestSuite
## The deeper floors' creatures as modelled in Blender (`tools/art/blender`) and brought in by
## `tools/art/build_character.gd`: each a skeleton and one skinned mesh with no material of its
## own, its textures compressed for the graphics card, and the clips the game plays, marked up
## with how fast it walks and when its blow lands. The creature built in code stays behind each
## one, for a floor drawn before its model was made.

## Every creature of the deeper floors, by biome.
const DEEP: Array[StringName] = [
	&"plague_rat",
	&"warren_thief",
	&"plague_carrier",
	&"cave_spider",
	&"web_weaver",
	&"abyss_lurker",
	&"royal_footman",
	&"fortress_crossbowman",
	&"blacksteel_knight",
	&"crypt_drakeling",
	&"crypt_salamander",
	&"crypt_drake",
	&"void_assassin",
	&"hollow_witch",
	&"rift_horror",
	&"ancient_sentinel",
	&"lamplighter",
	&"revenant_guard",
]


func _scene_of(id: StringName) -> Node3D:
	return auto_free((load(CharacterModels.scene_path(id)) as PackedScene).instantiate())


func _moves_of(id: StringName) -> AnimationLibrary:
	var player: AnimationPlayer = _scene_of(id).find_child("AnimationPlayer", true, false)
	return player.get_animation_library(CharacterModels.LIBRARY)


func test_every_deep_creature_has_a_model_and_the_one_built_in_code_behind_it() -> void:
	for id in DEEP:
		assert_bool(CharacterModels.has_model(id)).override_failure_message(String(id)).is_true()
		assert_float(CharacterModels.height_of(id)).override_failure_message(String(id)).is_greater(
			0.1
		)
		assert_bool(CreatureModels.has_model(id)).is_true()


func test_each_is_one_skinned_mesh_the_view_paints_standing_as_tall_as_it_is_drawn() -> void:
	for id in DEEP:
		var scene: Node3D = _scene_of(id)
		assert_object(scene.find_child("Skeleton3D", true, false)).is_not_null()
		var meshes: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		assert_int(meshes.size()).override_failure_message(String(id)).is_equal(1)
		var body: MeshInstance3D = meshes[0]
		assert_object(body.skin).is_not_null()
		for surface in body.mesh.get_surface_count():
			assert_object(body.mesh.surface_get_material(surface)).is_null()
		var bounds: AABB = body.get_aabb()
		var tall: float = CharacterModels.height_of(id)
		# On the floor (a rift horror floats a hand over it), and about as tall as it is listed.
		assert_float(bounds.position.y).override_failure_message(String(id)).is_between(-0.05, 0.3)
		var top: float = bounds.position.y + bounds.size.y
		assert_float(top).override_failure_message("%s: %.2f of %.2f" % [id, top, tall]).is_between(
			tall * 0.7, tall * 1.6
		)


func test_its_textures_are_there_and_compressed_for_the_graphics_card() -> void:
	for id in DEEP:
		for map in ["albedo", "normal", "metal_rough"]:
			var path: String = CharacterModels.texture_path(id, map)
			var texture: Texture2D = load(path) as Texture2D
			assert_object(texture).override_failure_message(path).is_not_null()
			assert_bool(texture is CompressedTexture2D).is_true()


func test_every_pose_the_game_draws_is_a_clip_marked_up_for_the_game() -> void:
	for id in DEEP:
		var moves: AnimationLibrary = _moves_of(id)
		for pose: StringName in [&"idle", &"walk", &"attack", &"hit", &"death"]:
			(
				assert_bool(moves.has_animation(pose))
				. override_failure_message("%s has no %s" % [id, pose])
				. is_true()
			)
			var looping: bool = moves.get_animation(pose).loop_mode == Animation.LOOP_LINEAR
			assert_bool(looping).is_equal(CharacterModels.LOOPING.has(pose))
		var walk: Animation = moves.get_animation(&"walk")
		var speed: float = walk.get_meta(CharacterModels.GROUND_SPEED, 0.0)
		assert_float(speed).override_failure_message("%s walks %.2f" % [id, speed]).is_between(
			0.4, 6.0
		)
		var attack: Animation = moves.get_animation(&"attack")
		var strike: float = attack.get_meta(CharacterModels.STRIKE_TIME, -1.0)
		assert_float(strike).override_failure_message(String(id)).is_greater(0.05)
		assert_float(strike).is_less(attack.length)


func test_a_drake_sweeps_with_its_tail_as_a_clip_of_its_own() -> void:
	for id: StringName in [&"crypt_drakeling", &"crypt_drake"]:
		var sweep: Animation = _moves_of(id).get_animation(&"sweep")
		assert_object(sweep).override_failure_message(String(id)).is_not_null()
		assert_float(sweep.get_meta(CharacterModels.STRIKE_TIME, -1.0)).is_between(
			0.05, sweep.length
		)
