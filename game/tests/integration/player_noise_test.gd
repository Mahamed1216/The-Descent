extends GdUnitTestSuite
## Proves the player actually makes a sound.
##
## Phase 4 built the noise bus, the hearing rules and the creature that listens,
## and tested all of it against hand-built NoiseEvents. The player emitted
## nothing, so every enemy was deaf to the one thing worth hearing and the whole
## suite stayed green. These drive the real player with real input and listen on
## the real bus.
##
## Held input rather than assignment, throughout. Setting [code]state[/code] by
## hand proves nothing: [code]_process_walking[/code] recomputes it from input
## every frame, before footsteps are emitted, so a hand set SPRINT is IDLE again
## by the time it would have mattered, and velocity decays under the step floor.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const SKELETON_PERCEPTION: String = "res://src/resources/perception/skeleton_perception.tres"

var _heard: Array[NoiseEvent] = []


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1234)

	_heard = []
	var bus: NoiseBus = auto_free(NoiseBus.new())
	add_child(bus)
	bus.noise_emitted.connect(func(event: NoiseEvent) -> void: _heard.append(event))


func after_test() -> void:
	RunState.reset()


## One runner per test. Two live runners silently abort the whole suite.
func _runner() -> GdUnitSceneRunner:
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	return runner


func _loudest(kind: StringName) -> float:
	var loudest: float = 0.0
	for event in _heard:
		if event.kind == kind:
			loudest = maxf(loudest, event.loudness)
	return loudest


## Emptied in place rather than reassigned, so the listener keeps filling the
## array the assertions read.
func _forget() -> void:
	_heard.clear()


# --- The player is audible at all --------------------------------------------


func test_a_standing_player_makes_no_footsteps() -> void:
	var runner: GdUnitSceneRunner = _runner()
	await runner.simulate_frames(40)

	assert_int(runner.scene().state).is_equal(Player.State.IDLE)
	assert_float(_loudest(&"footstep")).is_equal_approx(0.0, 0.001)


func test_walking_makes_a_sound() -> void:
	# The Phase 4 debt, paid. Before this the player was silent.
	var runner: GdUnitSceneRunner = _runner()
	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(30)

	assert_int(runner.scene().state).is_equal(Player.State.WALK)
	(
		assert_float(_loudest(&"footstep"))
		. override_failure_message("the player made no sound at all while walking")
		. is_greater(0.0)
	)


func test_sprinting_is_louder_than_walking() -> void:
	# What makes moving carefully a real choice.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(45)
	var walking: float = _loudest(&"footstep")
	assert_int(player.state).is_equal(Player.State.WALK)

	_forget()
	runner.simulate_key_press(KEY_SHIFT)
	await runner.simulate_frames(45)
	assert_int(player.state).override_failure_message("the player never reached a sprint").is_equal(
		Player.State.SPRINT
	)

	assert_float(_loudest(&"footstep")).is_greater(walking)


func test_swinging_makes_a_sound() -> void:
	var runner: GdUnitSceneRunner = _runner()
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(10)

	assert_float(_loudest(&"swing")).is_greater(0.0)


# --- Equipment scales it -----------------------------------------------------


func test_a_silencing_multiplier_makes_the_player_inaudible() -> void:
	# What the named unique Nothing produces. Both the bus and the hearing rules
	# already refuse a loudness of zero, so this is genuinely silent rather than
	# merely quiet, which no amount of armour can manage on its own.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	player.noise_multiplier = 0.0

	runner.simulate_key_press(KEY_D)
	runner.simulate_key_press(KEY_SHIFT)
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(45)
	# Movement happens in physics ticks, which a loaded suite can starve out of
	# forty five idle frames; this failed twice in full runs and never alone. More
	# waiting only gives a leaking noise more chances to be heard.
	for i in 60:
		if player.velocity.length() > 12.0:
			break
		await runner.simulate_frames(1)

	# Proves the silence is the multiplier and not a player who never moved.
	assert_float(player.velocity.length()).is_greater(12.0)
	(
		assert_array(_heard)
		. override_failure_message("a silenced player still announced a noise")
		. is_empty()
	)


func test_quiet_armour_reduces_how_far_a_step_carries() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()

	# Frames sixteen milliseconds apart, so steps are taken whatever the frame rate: on an idle
	# machine the frames alone could end before the first step.
	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(30, 16)
	var at_full: float = _loudest(&"footstep")

	_forget()
	player.noise_multiplier = 0.35
	await runner.simulate_frames(45, 16)
	var muffled: float = _loudest(&"footstep")

	assert_float(muffled).is_less(at_full)
	assert_float(muffled).is_greater(0.0)


# --- Through to a creature that listens ---------------------------------------


func test_a_real_sprint_is_heard_through_a_wall_but_a_walk_is_not() -> void:
	# The tactical point of walking, end to end: loudness the real player really
	# announced, against the real hearing rules, through a real wall, heard by
	# the profile the catacomb skeletons actually carry. The geometry is authored
	# rather than sampled so the result does not depend on how far the player
	# happened to travel while the keys were held.
	var runner: GdUnitSceneRunner = _runner()
	runner.simulate_key_press(KEY_D)
	await runner.simulate_frames(45)
	var walking: float = _loudest(&"footstep")

	_forget()
	runner.simulate_key_press(KEY_SHIFT)
	await runner.simulate_frames(45)
	var sprinting: float = _loudest(&"footstep")

	var profile: PerceptionProfile = load(SKELETON_PERCEPTION)
	var wall: PackedVector2Array = Occlusion.rect_to_segments(Rect2(60.0, -200.0, 16.0, 400.0))
	var listener: Vector2 = Vector2(100.0, 0.0)
	var sprint: NoiseEvent = NoiseEvent.new(Vector2.ZERO, sprinting, &"footstep")
	var walk: NoiseEvent = NoiseEvent.new(Vector2.ZERO, walking, &"footstep")

	(
		assert_bool(Hearing.is_audible(listener, sprint, profile, wall))
		. override_failure_message("a sprint should carry through a wall at this range")
		. is_true()
	)
	(
		assert_bool(Hearing.is_audible(listener, walk, profile, wall))
		. override_failure_message("a walk should not carry through a wall")
		. is_false()
	)
	# Proves the wall did the muffling rather than the distance.
	(
		assert_bool(Hearing.is_audible(listener, walk, profile, PackedVector2Array()))
		. override_failure_message("the same walk should be heard with the wall taken away")
		. is_true()
	)


func test_a_silenced_player_is_inaudible_even_standing_beside_a_listener() -> void:
	var profile: PerceptionProfile = PerceptionProfile.new()
	var silent: NoiseEvent = NoiseEvent.new(Vector2.ZERO, 0.0, &"footstep")

	(
		assert_bool(Hearing.is_audible(Vector2(4.0, 0.0), silent, profile, PackedVector2Array()))
		. is_false()
	)
