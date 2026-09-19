extends GdUnitTestSuite
## Drives the real player scene through simulated input, so the wiring between
## the controller and the domain rules is verified, not just the rules.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const PLINTH_SCENE: String = "res://src/scenes/interactables/debug_plinth.tscn"


func _runner() -> GdUnitSceneRunner:
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	return runner


func test_player_scene_instantiates_with_its_profiles() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	assert_object(player.movement_profile).is_not_null()
	assert_object(player.stamina_profile).is_not_null()
	assert_object(player.get_stamina()).is_not_null()
	assert_float(player.get_stamina().get_ratio()).is_equal_approx(1.0, 0.001)


func test_holding_a_direction_moves_the_player() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var start: Vector2 = player.global_position

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(30)
	# Movement is decided in physics ticks, which a heavily loaded machine can
	# starve out of thirty idle frames. Bounded, so a player who never moves still
	# fails.
	for i in 60:
		if player.global_position.x > start.x and player.state == Player.State.WALK:
			break
		await runner.simulate_frames(1)

	assert_float(player.global_position.x).is_greater(start.x)
	assert_int(player.state).is_equal(Player.State.WALK)


func test_releasing_input_returns_the_player_to_idle() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(10)
	runner.simulate_key_release(KEY_D)
	await runner.simulate_frames(60)

	assert_int(player.state).is_equal(Player.State.IDLE)
	assert_vector(player.velocity).is_equal(Vector2.ZERO)


func test_facing_follows_the_direction_held() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_W)
	await runner.simulate_frames(10)
	assert_int(player.facing).is_equal(Facing.Direction.NORTH)

	runner.simulate_key_release(KEY_W)
	runner.simulate_key_press(KEY_A)
	await runner.simulate_frames(10)
	assert_int(player.facing).is_equal(Facing.Direction.WEST)


func test_sprinting_drains_stamina_and_is_faster() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(45)
	var walk_speed: float = player.velocity.length()
	var stamina_before: float = player.get_stamina().get_current()

	runner.simulate_key_press(KEY_SHIFT)
	await runner.simulate_frames(45)

	assert_float(player.velocity.length()).is_greater(walk_speed)
	assert_float(player.get_stamina().get_current()).is_less(stamina_before)
	assert_int(player.state).is_equal(Player.State.SPRINT)


func test_stamina_regenerates_after_the_delay() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	runner.simulate_key_press(KEY_SHIFT)
	await runner.simulate_frames(60)
	var drained: float = player.get_stamina().get_current()
	assert_float(drained).is_less(100.0)

	runner.simulate_key_release(KEY_SHIFT)
	runner.simulate_key_release(KEY_D)
	await runner.simulate_frames(120)

	assert_float(player.get_stamina().get_current()).is_greater(drained)


func test_dodge_costs_stamina_and_bursts_forward() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var stamina_before: float = player.get_stamina().get_current()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(2)
	runner.simulate_key_press(KEY_SPACE)
	await runner.simulate_frames(2)

	assert_bool(player.is_dodging()).is_true()
	assert_int(player.state).is_equal(Player.State.DODGE)
	assert_float(player.get_stamina().get_current()).is_equal_approx(
		stamina_before - player.stamina_profile.dodge_cost, 1.0
	)
	# The burst is clearly faster than a walk.
	assert_float(player.velocity.length()).is_greater(player.movement_profile.base_speed)


func test_dodge_ends_and_returns_control() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(2)
	runner.simulate_key_press(KEY_SPACE)
	await runner.simulate_frames(2)
	assert_bool(player.is_dodging()).is_true()

	runner.simulate_key_release(KEY_SPACE)
	await runner.simulate_frames(40)
	assert_bool(player.is_dodging()).is_false()


func test_dodge_is_refused_without_enough_stamina() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	# Empty the pool directly, which is what a long sprint would do.
	player.get_stamina().drain(100.0)
	assert_bool(player.get_stamina().is_exhausted()).is_true()

	runner.simulate_key_press(KEY_SPACE)
	await runner.simulate_frames(3)

	assert_bool(player.is_dodging()).is_false()
	assert_int(player.state).is_not_equal(Player.State.DODGE)


func test_exhausted_player_cannot_sprint() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	player.get_stamina().drain(100.0)

	runner.simulate_key_press(KEY_D)
	runner.simulate_key_press(KEY_SHIFT)
	await runner.simulate_frames(30)

	assert_int(player.state).is_equal(Player.State.WALK)


func test_carried_weight_slows_the_player() -> void:
	# One runner, loading the same player up mid-run. This previously used two
	# runners and passed for the wrong reason: only one of two live scene
	# runners drives its scene, so the burdened player simply never moved and
	# zero compared favourably against any speed at all.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(90)
	var light_speed: float = player.velocity.length()
	assert_float(light_speed).is_greater(0.0)

	player.carried_load_ratio = 1.0
	await runner.simulate_frames(90)

	assert_float(player.velocity.length()).is_less(light_speed)


func test_disabling_input_stops_the_player_responding() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	player.input_enabled = false

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(30)

	assert_int(player.state).is_equal(Player.State.IDLE)


func test_interaction_target_is_found_and_used() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	var plinth: Interactable = auto_free(load(PLINTH_SCENE).instantiate())
	player.get_parent().add_child(plinth)
	# Directly ahead of the default southward facing, inside interaction range.
	plinth.global_position = player.global_position + Vector2(0.0, 28.0)
	await runner.simulate_frames(4)

	assert_object(player.get_interaction_target()).is_same(plinth)
	assert_bool(player.interact()).is_true()
	assert_int(plinth.use_count).is_equal(1)


func test_disabled_interactable_is_never_targeted() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	var plinth: Interactable = auto_free(load(PLINTH_SCENE).instantiate())
	plinth.enabled = false
	player.get_parent().add_child(plinth)
	plinth.global_position = player.global_position + Vector2(0.0, 28.0)
	await runner.simulate_frames(4)

	assert_object(player.get_interaction_target()).is_null()
	assert_bool(player.interact()).is_false()


func test_interact_with_no_target_is_harmless() -> void:
	var runner: GdUnitSceneRunner = _runner()
	assert_bool(runner.scene().interact()).is_false()
