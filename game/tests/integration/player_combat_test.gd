extends GdUnitTestSuite
## Verifies the player's combat wiring against a practice dummy.
##
## The unit tests prove the rules. These prove the controller honours them: that
## a tap is a light swing and a hold is a heavy one, that a swing only lands
## inside its active window, and that death takes control away.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const DUMMY_SCENE: String = "res://src/scenes/combat/practice_dummy.tscn"


func _runner() -> GdUnitSceneRunner:
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	return runner


## Runs frames until [param predicate] holds, or gives up after [param limit].
##
## Guard and swing state are decided in [code]_physics_process[/code], but
## [code]simulate_frames[/code] advances idle frames, and the two do not run at a
## fixed ratio. A short fixed wait can therefore contain no physics tick at all
## under load, which made these tests pass alone and fail roughly one full suite
## run in five. Waiting for the condition removes the race without weakening the
## assertion: a state that never arrives still fails, it just fails honestly.
func _until(runner: GdUnitSceneRunner, predicate: Callable, limit: int = 40) -> void:
	for i in limit:
		if predicate.call():
			return
		await runner.simulate_frames(1)


## Places a dummy in front of the player, who faces south by default.
func _dummy_in_front(player: Player, distance: float = 32.0) -> PracticeDummy:
	var dummy: PracticeDummy = auto_free(load(DUMMY_SCENE).instantiate())
	player.get_parent().add_child(dummy)
	dummy.global_position = player.global_position + Vector2(0.0, distance)
	dummy.facing = Vector2.UP
	return dummy


func test_the_player_starts_alive_and_armed() -> void:
	var player: Player = _runner().scene()

	assert_object(player.weapon).is_not_null()
	assert_object(player.get_combatant()).is_not_null()
	assert_float(player.get_combatant().get_health().get_ratio()).is_equal_approx(1.0, 0.001)
	assert_bool(player.is_attacking()).is_false()


func test_a_tap_lands_a_light_swing() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var dummy: PracticeDummy = _dummy_in_front(player)
	var before: float = dummy.get_combatant().get_health().get_current()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(30, 16)

	assert_float(dummy.get_combatant().get_health().get_current()).is_less(before)


func test_a_swing_costs_stamina() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var before: float = player.get_stamina().get_current()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(6)

	assert_float(player.get_stamina().get_current()).is_less(before)


func test_holding_the_button_commits_to_a_heavy_swing() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var seen: Array[AttackDefinition] = []
	player.attack_started.connect(func(attack: AttackDefinition) -> void: seen.append(attack))

	runner.simulate_mouse_button_press(MOUSE_BUTTON_LEFT)
	# Held well past the 0.28s heavy threshold, whatever the frame rate: forty frames sixteen
	# milliseconds apart. Forty frames alone took under 0.28s on an idle machine.
	await runner.simulate_frames(40, 16)
	runner.simulate_mouse_button_release(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(4)

	assert_int(seen.size()).is_equal(1)
	assert_str(str(seen[0].id)).is_equal("sword_heavy")


func test_a_quick_tap_stays_a_light_swing() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var seen: Array[AttackDefinition] = []
	player.attack_started.connect(func(attack: AttackDefinition) -> void: seen.append(attack))

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(4)

	assert_int(seen.size()).is_equal(1)
	assert_str(str(seen[0].id)).is_equal("sword_light")


func test_a_heavy_swing_hurts_more_than_a_light_one() -> void:
	# One runner, one dummy, healed between swings. Two live scene runners in a
	# single test do not both drive their scenes, which shows up here as a swing
	# that silently never lands.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var dummy: PracticeDummy = _dummy_in_front(player)
	var health: HealthPool = dummy.get_combatant().get_health()

	# Frames sixteen milliseconds apart throughout, so each wait is long enough whatever the frame
	# rate: on an idle machine the frames alone could end before a swing landed or a hold counted.
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(35, 16)
	var light_damage: float = health.get_capacity() - health.get_current()

	health.heal(health.get_capacity())
	player.get_stamina().restore(100.0)

	runner.simulate_mouse_button_press(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(25, 16)
	runner.simulate_mouse_button_release(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(45, 16)
	var heavy_damage: float = health.get_capacity() - health.get_current()

	assert_float(light_damage).is_greater(0.0)
	assert_float(heavy_damage).is_greater(light_damage)


func test_a_swing_misses_a_target_behind_the_player() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	# Player faces south by default, so north is behind.
	var dummy: PracticeDummy = _dummy_in_front(player, -32.0)
	var before: float = dummy.get_combatant().get_health().get_current()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(30)

	assert_float(dummy.get_combatant().get_health().get_current()).is_equal_approx(before, 0.001)


func test_a_swing_misses_a_target_out_of_reach() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var dummy: PracticeDummy = _dummy_in_front(player, 136.0)
	var before: float = dummy.get_combatant().get_health().get_current()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(30)

	assert_float(dummy.get_combatant().get_health().get_current()).is_equal_approx(before, 0.001)


func test_one_swing_lands_only_once() -> void:
	# The active window spans several frames, so without a guard the same swing
	# would hit on every one of them.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var dummy: PracticeDummy = _dummy_in_front(player)
	var hits: Array[int] = [0]
	dummy.struck.connect(
		func(_outcome: DefenceOutcome, _result: DamageResult) -> void: hits[0] += 1
	)

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(40)

	assert_int(hits[0]).is_equal(1)


func test_repeated_swings_eventually_kill() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var dummy: PracticeDummy = _dummy_in_front(player)

	for i in 8:
		runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		# Sixteen milliseconds apart: long enough for each swing to land whatever the frame rate.
		await runner.simulate_frames(45, 16)
		# Stamina has to come back or the swings stop landing.
		player.get_stamina().restore(40.0)

	assert_bool(dummy.get_combatant().get_health().is_dead()).is_true()


func test_a_swing_is_refused_without_the_stamina_for_it() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	player.get_stamina().drain(100.0)

	var started: Array[int] = [0]
	player.attack_started.connect(func(_a: AttackDefinition) -> void: started[0] += 1)

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(6)

	assert_int(started[0]).is_equal(0)


# --- Guarding --------------------------------------------------------------


func test_holding_the_right_button_raises_the_guard() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())

	assert_bool(player.is_guarding()).is_true()
	assert_int(player.state).is_equal(Player.State.BLOCK)


func test_releasing_the_button_lowers_the_guard() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	assert_bool(player.is_guarding()).is_true()

	runner.simulate_mouse_button_release(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return not player.is_guarding())

	assert_bool(player.is_guarding()).is_false()


func test_a_raised_guard_rules_out_sprinting() -> void:
	# Backing away behind a shield has to be slower than simply running.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	runner.simulate_key_press(KEY_SHIFT)
	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await runner.simulate_frames(40)

	assert_int(player.state).is_equal(Player.State.BLOCK)
	assert_float(player.velocity.length()).is_less(player.movement_profile.base_speed)


func test_swinging_drops_the_guard() -> void:
	# A weapon cannot be in two places at once.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	assert_bool(player.is_guarding()).is_true()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _until(runner, func() -> bool: return not player.is_guarding())

	assert_bool(player.is_guarding()).is_false()


# --- Taking a blow ---------------------------------------------------------


func test_an_unguarded_player_takes_full_damage() -> void:
	var player: Player = _runner().scene()
	var packet: DamagePacket = DamagePacket.new(20.0, DamageType.Kind.SLASH, 5.0)
	packet.origin = player.global_position + Vector2(0.0, 40.0)

	var health: HealthPool = player.get_combatant().get_health()
	var outcome: DefenceOutcome = player.receive_attack(packet)

	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.HIT)
	assert_float(health.get_current()).is_equal_approx(health.get_capacity() - 20.0, 0.01)


func test_dying_takes_control_away_and_reports_it() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	var deaths: Array[int] = [0]
	player.died.connect(func() -> void: deaths[0] += 1)

	var packet: DamagePacket = DamagePacket.new(500.0, DamageType.Kind.SLASH, 0.0)
	packet.origin = player.global_position + Vector2(0.0, 40.0)
	player.receive_attack(packet)
	await _until(runner, func() -> bool: return player.state == Player.State.DEAD)

	assert_int(deaths[0]).is_equal(1)
	assert_int(player.state).is_equal(Player.State.DEAD)
	assert_bool(player.input_enabled).is_false()


func test_a_dead_player_stops_moving() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(20)

	var packet: DamagePacket = DamagePacket.new(500.0, DamageType.Kind.SLASH, 0.0)
	packet.origin = player.global_position
	player.receive_attack(packet)
	await runner.simulate_frames(60)

	assert_vector(player.velocity).is_equal(Vector2.ZERO)
