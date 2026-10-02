extends GdUnitTestSuite
## The cast's models as `tools/art/build_character.gd` writes them: a skeleton, a skinned
## mesh with no material of its own, and every clip, retargeted and marked up, beside
## textures compressed for the graphics card.

## The characters that have been brought in.
const BUILT: Array[StringName] = [&"player", &"skeleton_rattler", &"skeleton_warrior", &"bone_hulk"]


func _scene_of(id: StringName) -> Node3D:
	return auto_free((load(CharacterModels.scene_path(id)) as PackedScene).instantiate())


func _moves_of(id: StringName) -> AnimationLibrary:
	var player: AnimationPlayer = _scene_of(id).find_child("AnimationPlayer", true, false)
	return player.get_animation_library(CharacterModels.LIBRARY)


func test_every_character_brought_in_has_a_model_and_one_left_out_has_none() -> void:
	for id in BUILT:
		assert_bool(CharacterModels.has_model(id)).override_failure_message(String(id)).is_true()
	assert_bool(CharacterModels.has_model(&"no_such_creature")).is_false()
	assert_bool(CharacterModels.has_model(&"")).is_false()


func test_a_model_is_a_skeleton_and_a_skinned_mesh_the_view_paints() -> void:
	for id in BUILT:
		var scene: Node3D = _scene_of(id)
		var skeleton: Skeleton3D = scene.find_child("Skeleton3D", true, false)
		assert_object(skeleton).is_not_null()
		for bone in ["Hips", "Spine", "LeftHand", "RightHand", "LeftForeArm", "LeftToeBase"]:
			assert_int(skeleton.find_bone(bone)).override_failure_message(bone).is_greater_equal(0)
		var meshes: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		assert_int(meshes.size()).is_equal(1)
		var body: MeshInstance3D = meshes[0]
		assert_object(body.skin).is_not_null()
		# No material of its own: the view's keeps the darkness rule.
		for surface in body.mesh.get_surface_count():
			assert_object(body.mesh.surface_get_material(surface)).is_null()
		# Bound in metres, standing on the floor, as tall as the character is in the game.
		var bounds: AABB = body.get_aabb()
		assert_float(bounds.position.y).is_equal_approx(0.0, 0.02)
		assert_float(bounds.size.y).override_failure_message("%s: %s" % [id, bounds]).is_between(
			1.3, 2.6
		)


func test_its_textures_are_there_and_compressed_for_the_graphics_card() -> void:
	for id in BUILT:
		for map in ["albedo", "normal", "metal_rough"]:
			var path: String = CharacterModels.texture_path(id, map)
			var texture: Texture2D = load(path) as Texture2D
			assert_object(texture).override_failure_message(path).is_not_null()
			assert_int(texture.get_width()).is_equal(1024)
			assert_bool(texture is CompressedTexture2D).is_true()
		var material: ShaderMaterial = WorldMaterials.character(id)
		assert_bool(material.get_shader_parameter("has_normal_map")).is_true()
		assert_bool(material.get_shader_parameter("has_metal_rough_map")).is_true()


func test_every_pose_the_game_draws_is_a_clip_and_only_the_idle_and_walk_loop() -> void:
	for id in BUILT:
		var moves: AnimationLibrary = _moves_of(id)
		for pose: StringName in [&"idle", &"walk", &"attack", &"hit", &"death"]:
			(
				assert_bool(moves.has_animation(pose))
				. override_failure_message("%s has no %s" % [id, pose])
				. is_true()
			)
			var looping: bool = moves.get_animation(pose).loop_mode == Animation.LOOP_LINEAR
			assert_bool(looping).is_equal(CharacterModels.LOOPING.has(pose))
	# The delver parries with a weapon and guards behind a shield.
	assert_bool(_moves_of(&"player").has_animation(&"block")).is_true()
	assert_bool(_moves_of(&"player").has_animation(&"guard")).is_true()


func test_a_walk_knows_how_fast_its_feet_carry_it() -> void:
	for id in BUILT:
		var walk: Animation = _moves_of(id).get_animation(&"walk")
		var speed: float = walk.get_meta(CharacterModels.GROUND_SPEED, 0.0)
		# Somewhere between a stroll and a sprint, so the game's speeds play it near its own.
		assert_float(speed).override_failure_message("%s walks %.2f" % [id, speed]).is_between(
			1.0, 5.0
		)


func test_a_walk_stays_over_the_spot_the_game_stands_it_on() -> void:
	for id in BUILT:
		var walk: Animation = _moves_of(id).get_animation(&"walk")
		var track: int = walk.find_track(
			NodePath("Armature/Skeleton3D:Hips"), Animation.TYPE_POSITION_3D
		)
		assert_int(track).is_greater_equal(0)
		var first: Vector3 = walk.track_get_key_value(track, 0)
		var last: Vector3 = walk.track_get_key_value(track, walk.track_get_key_count(track) - 1)
		# Its hips end where they began across the floor, however high they bob.
		assert_float(Vector2(last.x - first.x, last.z - first.z).length()).is_less(1.0)


func test_an_attack_knows_when_its_blow_lands_and_a_guard_when_it_is_up() -> void:
	for id in BUILT:
		var attack: Animation = _moves_of(id).get_animation(&"attack")
		var strike: float = attack.get_meta(CharacterModels.STRIKE_TIME, -1.0)
		assert_float(strike).is_greater(0.1)
		assert_float(strike).is_less(attack.length)
	for pose: StringName in [&"block", &"guard"]:
		var held: Animation = _moves_of(&"player").get_animation(pose)
		var hold: float = held.get_meta(CharacterModels.HOLD_TIME, -1.0)
		assert_float(hold).is_greater(0.1)
		assert_float(hold).is_less(held.length)


func test_a_warrior_carries_the_cleaver_and_shield_it_was_drawn_with() -> void:
	var carried: Dictionary = CharacterModels.carried_by(&"skeleton_warrior")
	assert_str(carried[CharacterModels.RIGHT]).is_equal("warrior_cleaver")
	assert_str(carried[CharacterModels.LEFT]).is_equal("round_shield")
	assert_bool(CharacterModels.carried_by(&"skeleton_rattler").is_empty()).is_true()
	for kind: StringName in carried.values():
		assert_bool(HeldModels.builds(kind)).is_true()
