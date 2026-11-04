extends GdUnitTestSuite
## One of the cast drawn as its model: where it stands and which way it turns, the clip it
## plays and at what pace, what it holds, and that it keeps the darkness and casts no shadow.

const STEP: float = 1.0 / 60.0


## The 2D character a model is drawn from, stood in for.
class StandIn:
	extends Node2D

	var velocity: Vector2 = Vector2.ZERO
	var swing_timing: Vector3 = Vector3(-1.0, 0.0, 0.0)
	var weapon: ItemDefinition = null
	var shield: ItemDefinition = null
	var light_item: LightItem = null
	var facing: Vector2 = Vector2.DOWN
	var guarding: bool = false
	var fallen: float = 0.0
	var look: CharacterLook = null
	var action_timing: float = -1.0

	func get_facing_vector() -> Vector2:
		return facing

	func fallen_for() -> float:
		return fallen

	func is_carrying_torch() -> bool:
		return light_item != null

	func is_guarding() -> bool:
		return guarding


func _item(path: String) -> ItemDefinition:
	return load("res://src/resources/items/%s.tres" % path) as ItemDefinition


func _actor() -> StandIn:
	var actor: StandIn = auto_free(StandIn.new())
	add_child(actor)
	return actor


func _view(id: StringName = &"player") -> CharacterView:
	var view: CharacterView = auto_free(CharacterView.new())
	add_child(view)
	assert_bool(view.show_as(id)).is_true()
	return view


func _play(view: CharacterView, actor: StandIn, pose: StringName, seconds: float) -> void:
	var time: float = 0.0
	while time < seconds:
		view.update(STEP, actor, pose, Vector3.ZERO, Color.WHITE, false)
		time += STEP


func _clip_position(view: CharacterView) -> float:
	var player: AnimationPlayer = view.find_child("AnimationPlayer", true, false)
	return player.current_animation_position


func test_a_character_without_a_model_is_not_drawn_as_one() -> void:
	var view: CharacterView = auto_free(CharacterView.new())
	add_child(view)
	assert_bool(view.show_as(&"no_such_creature")).is_false()


func test_it_stands_upright_on_the_feet_facing_the_way_the_thing_faces() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	actor.facing = Vector2.RIGHT
	var feet: Vector3 = Vector3(3.0, 0.25, 7.0)
	view.update(STEP, actor, &"idle", feet, Color.WHITE, false)
	assert_vector(view.global_position).is_equal_approx(feet, Vector3.ONE * 0.0001)
	# Facing east on the plane is facing plus x in the picture, turned from facing south.
	assert_float(view.get_yaw()).is_equal_approx(PI * 0.5, 0.0001)
	var forward: Vector3 = view.global_basis.z.normalized()
	assert_vector(forward).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
	assert_float(view.global_basis.y.normalized().dot(Vector3.UP)).is_equal_approx(1.0, 0.0001)


func test_it_turns_round_at_its_own_pace_rather_than_snapping() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	actor.facing = Vector2.RIGHT
	view.update(STEP, actor, &"idle", Vector3.ZERO, Color.WHITE, false)
	actor.facing = Vector2.LEFT
	view.update(STEP, actor, &"idle", Vector3.ZERO, Color.WHITE, false)
	var turned: float = absf(wrapf(view.get_yaw() - PI * 0.5, -PI, PI))
	assert_float(turned).is_equal_approx(CharacterView.TURN_RATE * STEP, 0.0001)
	_play(view, actor, &"idle", 1.0)
	assert_float(absf(wrapf(view.get_yaw() + PI * 0.5, -PI, PI))).is_less(0.001)


func test_a_walk_is_played_as_fast_as_the_thing_moves() -> void:
	var slow: CharacterView = _view()
	var fast: CharacterView = _view()
	var ambling: StandIn = _actor()
	var hurrying: StandIn = _actor()
	var walk: Animation = (
		(slow.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/walk")
	)
	var ground: float = walk.get_meta(CharacterModels.GROUND_SPEED)
	# Both well inside the paces a walk is played at.
	ambling.velocity = Vector2(WorldSpace.PIXELS_PER_METRE * ground * 0.7, 0.0)
	hurrying.velocity = Vector2(WorldSpace.PIXELS_PER_METRE * ground * 1.4, 0.0)
	_play(slow, ambling, &"walk", 0.25)
	_play(fast, hurrying, &"walk", 0.25)
	assert_float(_clip_position(fast) / _clip_position(slow)).is_equal_approx(2.0, 0.05)


func test_an_attack_is_played_to_the_swing_so_its_blow_lands_when_the_game_s_can() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	var attack: Animation = (
		(view.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/attack")
	)
	var strike: float = attack.get_meta(CharacterModels.STRIKE_TIME)
	var at: float = 0.0
	while at <= 0.35:
		actor.swing_timing = Vector3(at, 0.3, 0.4)
		view.update(STEP, actor, &"attack", Vector3.ZERO, Color.WHITE, false)
		at += 0.01
	assert_str(view.get_pose()).is_equal("attack")
	# The middle of the window the blow can land in is the clip's blow.
	assert_float(_clip_position(view)).is_equal_approx(strike, 0.03)


func test_a_draw_is_played_as_far_as_the_bow_is_drawn_and_held_there() -> void:
	# Decision 0072: the clip reaches its full draw as the bow does, and holds it.
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	var draw: Animation = (
		(view.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/draw")
	)
	for share: float in [0.25, 0.5, 1.0]:
		actor.action_timing = share
		for step in 90:
			view.update(STEP, actor, &"draw", Vector3.ZERO, Color.WHITE, false)
		assert_str(view.get_pose()).is_equal("draw")
		assert_float(_clip_position(view)).is_equal_approx(
			share * draw.length * CharacterView.DRAW_SHARE, 0.02
		)


func test_a_cast_releases_as_the_spell_lands() -> void:
	var view: CharacterView = _view(&"mystic_delver")
	var actor: StandIn = _actor()
	var cast: Animation = (
		(view.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/cast")
	)
	actor.action_timing = 0.0
	view.update(STEP, actor, &"cast", Vector3.ZERO, Color.WHITE, false)
	actor.action_timing = 1.0
	for step in 120:
		view.update(STEP, actor, &"cast", Vector3.ZERO, Color.WHITE, false)
	assert_str(view.get_pose()).is_equal("cast")
	assert_float(_clip_position(view)).is_equal_approx(cast.length * CharacterView.CAST_SHARE, 0.02)


func test_it_wears_the_look_of_what_it_draws() -> void:
	var view: CharacterView = _view(&"knight_delver")
	var actor: StandIn = _actor()
	var body: MeshInstance3D = null
	for node in view.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).skin != null:
			body = node
	view.update(STEP, actor, &"idle", Vector3.ZERO, Color.WHITE, false)
	# No look is its body's own: every part clear, tinting nothing.
	for part in CharacterLook.PARTS:
		var own: Color = body.get_instance_shader_parameter(StringName("look_%s" % part))
		assert_float(own.a).is_equal(0.0)
	actor.look = CharacterLook.new()
	actor.look.cloth = 1
	actor.look.metal = 4
	view.update(STEP, actor, &"idle", Vector3.ZERO, Color.WHITE, false)
	assert_object(body.get_instance_shader_parameter(&"look_cloth")).is_equal(
		CharacterLook.CLOTH[0]
	)
	assert_object(body.get_instance_shader_parameter(&"look_metal")).is_equal(
		CharacterLook.METAL[3]
	)
	assert_float((body.get_instance_shader_parameter(&"look_skin") as Color).a).is_equal(0.0)
	# The mask that says which of the body is which, made from its own texture.
	var material: ShaderMaterial = body.material_override
	assert_bool(material.get_shader_parameter(&"has_look_mask")).is_true()
	assert_object(material.get_shader_parameter(&"look_mask_map")).is_not_null()


func test_a_block_is_a_parry_with_a_weapon_and_a_guard_behind_a_shield() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	actor.weapon = _item("weapons/iron_sword")
	_play(view, actor, &"block", 0.2)
	assert_str(view.get_pose()).is_equal("block")
	actor.shield = _item("shields/grave_shield")
	_play(view, actor, &"block", 0.2)
	assert_str(view.get_pose()).is_equal("guard")
	# A guard rises and holds there.
	_play(view, actor, &"block", 3.0)
	var guard: Animation = (
		(view.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/guard")
	)
	assert_float(_clip_position(view)).is_equal_approx(
		guard.get_meta(CharacterModels.HOLD_TIME), 0.001
	)


func test_a_death_plays_once_and_stays_down() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	var death: Animation = (
		(view.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/death")
	)
	_play(view, actor, &"death", death.length + 1.0)
	var down: float = _clip_position(view)
	assert_float(down).is_equal_approx(death.length, 0.01)
	_play(view, actor, &"death", 1.0)
	assert_float(_clip_position(view)).is_equal(down)


func test_a_body_that_fell_before_it_was_seen_goes_on_from_as_far_as_it_has_fallen() -> void:
	# Online, a fallen delver's remains are laid part way through the fall their delver was seen
	# to begin, and a body found long after lies where its fall ended (decision 0055): neither is
	# seen to fall again from its feet.
	var found: CharacterView = _view()
	var length: float = (
		(found.find_child("AnimationPlayer", true, false) as AnimationPlayer)
		. get_animation(&"moves/death")
		. length
	)
	var lying: StandIn = _actor()
	lying.fallen = INF
	found.update(STEP, lying, &"death", Vector3.ZERO, Color.WHITE, false)
	assert_float(_clip_position(found)).is_equal_approx(length, 0.01)

	var laid: CharacterView = _view()
	var midway: StandIn = _actor()
	midway.fallen = 1.5
	laid.update(STEP, midway, &"death", Vector3.ZERO, Color.WHITE, false)
	assert_float(_clip_position(laid)).is_equal_approx(1.5 + STEP, 0.001)

	# Seen to die, it falls from its feet.
	var seen: CharacterView = _view()
	seen.update(STEP, _actor(), &"death", Vector3.ZERO, Color.WHITE, false)
	assert_float(_clip_position(seen)).is_less(0.1)


func test_a_pose_the_model_has_no_clip_for_is_drawn_as_the_idle() -> void:
	var view: CharacterView = _view(&"skeleton_rattler")
	_play(view, _actor(), &"block", 0.1)
	assert_str(view.get_pose()).is_equal("idle")


func test_the_weapon_is_in_the_right_hand_and_the_torch_in_the_left() -> void:
	var actor: StandIn = _actor()
	actor.weapon = _item("weapons/iron_sword")
	actor.light_item = _item("lights/pitch_torch") as LightItem
	var held: Dictionary = CharacterView.holdings_of(actor, &"player")
	assert_str(held[CharacterView.RIGHT]).is_equal("iron_sword")
	assert_str(held[CharacterView.LEFT]).is_equal("pitch_torch")
	# A shield takes the left hand, and a lantern worn in the light slot hangs at the hip.
	actor.shield = _item("shields/bone_buckler")
	actor.light_item = _item("lights/bone_lantern") as LightItem
	held = CharacterView.holdings_of(actor, &"player")
	assert_str(held[CharacterView.LEFT]).is_equal("bone_buckler")
	assert_str(held[CharacterView.HIP]).is_equal("bone_lantern")
	# Nothing in hand is nothing held.
	assert_bool(CharacterView.holdings_of(_actor(), &"player").is_empty()).is_true()


func test_what_is_held_is_held_in_the_hand_and_a_torch_burns_at_its_head() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	actor.weapon = _item("weapons/iron_sword")
	actor.light_item = _item("lights/pitch_torch") as LightItem
	_play(view, actor, &"idle", 0.2)
	assert_str(view.held_at(CharacterView.RIGHT)).is_equal("iron_sword")
	assert_str(view.held_at(CharacterView.LEFT)).is_equal("pitch_torch")
	var skeleton: Skeleton3D = view.find_child("Skeleton3D", true, false)
	var left_hand: Vector3 = (
		(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("LeftHand")))
		. origin
	)
	var fires: Array[Array] = view.fires()
	assert_int(fires.size()).is_equal(1)
	var fire: Vector3 = fires[0][0]
	# The fire is the torch's length from the fist, and above it.
	assert_float(fire.distance_to(left_hand)).is_between(0.25, 0.65)
	assert_float(fire.y).is_greater(left_hand.y)
	# Put away, it is held no more.
	actor.light_item = null
	_play(view, actor, &"idle", STEP)
	assert_str(view.held_at(CharacterView.LEFT)).is_equal("")
	assert_array(view.fires()).is_empty()


func test_a_warrior_holds_its_cleaver_and_shield_with_nothing_equipped() -> void:
	var view: CharacterView = _view(&"skeleton_warrior")
	_play(view, _actor(), &"idle", 0.1)
	assert_str(view.held_at(CharacterView.RIGHT)).is_equal("warrior_cleaver")
	assert_str(view.held_at(CharacterView.LEFT)).is_equal("round_shield")


func test_it_keeps_the_darkness_as_a_card_would_and_casts_no_shadow() -> void:
	var view: CharacterView = _view(&"skeleton_warrior")
	var feet: Vector3 = Vector3(2.0, 0.0, 5.0)
	view.update(STEP, _actor(), &"idle", feet, Color(1.0, 0.5, 0.5), true)
	var body: MeshInstance3D = null
	for node in view.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		assert_int(mesh.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if mesh.skin != null:
			body = mesh
	assert_object(body).is_not_null()
	assert_object(body.material_override).is_same(WorldMaterials.character(&"skeleton_warrior"))
	# Masked at the spot it stands on, as the card it replaces was.
	var anchor: Vector4 = body.get_instance_shader_parameter(&"anchor")
	assert_vector(anchor).is_equal(Vector4(feet.x, feet.y, feet.z, 1.0))
	assert_object(body.get_instance_shader_parameter(&"tint")).is_equal(Color(1.0, 0.5, 0.5))
	# Drawn whole while the thing hides itself as a whole.
	view.update(STEP, _actor(), &"idle", feet, Color.WHITE, false)
	assert_float((body.get_instance_shader_parameter(&"anchor") as Vector4).w).is_equal(0.0)


func test_a_strike_from_behind_a_raised_shield_keeps_the_shield_arm_up() -> void:
	var view: CharacterView = _view()
	var actor: StandIn = _actor()
	actor.weapon = _item("weapons/iron_sword")
	actor.shield = _item("shields/grave_shield")
	var skeleton: Skeleton3D = view.find_child("Skeleton3D", true, false)
	var forearm: int = skeleton.find_bone("LeftForeArm")
	var player: AnimationPlayer = view.find_child("AnimationPlayer", true, false)
	var guard: Animation = player.get_animation(&"moves/guard")
	var track: int = guard.find_track(
		NodePath("Armature/Skeleton3D:LeftForeArm"), Animation.TYPE_ROTATION_3D
	)
	var raised: Quaternion = guard.rotation_track_interpolate(
		track, guard.get_meta(CharacterModels.HOLD_TIME)
	)

	actor.guarding = true
	actor.swing_timing = Vector3(0.25, 0.3, 0.4)
	view.update(STEP, actor, &"attack", Vector3.ZERO, Color.WHITE, false)
	assert_str(view.get_pose()).is_equal("attack")
	var held: Quaternion = skeleton.get_bone_pose_rotation(forearm)
	assert_float(held.angle_to(raised)).is_less(0.005)

	# Struck with the guard down, the shield arm swings with the attack.
	actor.guarding = false
	for step in 10:
		view.update(STEP, actor, &"attack", Vector3.ZERO, Color.WHITE, false)
	assert_float(skeleton.get_bone_pose_rotation(forearm).angle_to(raised)).is_greater(0.01)
