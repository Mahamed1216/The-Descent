extends GdUnitTestSuite
## Guards hearing: how far a noise carries and what a wall does to it.
##
## Split from enemy_perception_test.gd, which covers sight and the rule that a
## creature's knowledge goes stale.
const WALL_X: float = 60.0


func _profile() -> PerceptionProfile:
	var profile: PerceptionProfile = PerceptionProfile.new()
	profile.sight_range = 200.0
	profile.fov_degrees = 140.0
	profile.dark_sight_range = 0.0
	profile.hearing_sensitivity = 1.0
	profile.hearing_wall_penalty = 90.0
	profile.awareness_gain = 3.5
	profile.awareness_decay = 0.55
	profile.hearing_awareness = 0.45
	profile.memory_seconds = 7.0
	return profile


func _torch(position: Vector2, radius: float = 120.0) -> LightSource:
	return LightSource.new(position, radius)


## A solid wall at x = 60, from y = -120 to y = 120.
func _wall() -> PackedVector2Array:
	return PackedVector2Array([Vector2(WALL_X, -120.0), Vector2(WALL_X, 120.0)])


func _no_walls() -> PackedVector2Array:
	return PackedVector2Array()


# --- The acceptance test ---------------------------------------------------


func test_last_known_position_goes_stale_when_the_target_is_unseen() -> void:
	# The heart of the criterion. A creature sees the player, the light dies,
	# the player walks away, and the creature still believes they are where they
	# were standing when it last saw them.
	var perception: EnemyPerception = EnemyPerception.new()
	var profile: PerceptionProfile = _profile()
	var lit: Array[LightSource] = [_torch(Vector2(80.0, 0.0))]
	var dark: Array[LightSource] = []

	perception.sense(
		Vector2.ZERO, Vector2.RIGHT, Vector2(80.0, 0.0), profile, _no_walls(), lit, 0.1
	)
	assert_bool(perception.is_target_visible()).is_true()
	assert_vector(perception.get_last_known_position()).is_equal(Vector2(80.0, 0.0))

	# The torch goes out and the player walks a long way off.
	for step in 20:
		perception.sense(
			Vector2.ZERO,
			Vector2.RIGHT,
			Vector2(80.0 + float(step) * 5.0, 0.0),
			profile,
			_no_walls(),
			dark,
			0.1
		)

	assert_bool(perception.is_target_visible()).is_false()
	(
		assert_vector(perception.get_last_known_position())
		. override_failure_message("the creature tracked a target it could not see")
		. is_equal(Vector2(80.0, 0.0))
	)


func test_a_wall_between_them_freezes_what_the_creature_knows() -> void:
	# The same rule with geometry instead of darkness: stepping behind a wall
	# must stop updating the creature's knowledge.
	var perception: EnemyPerception = EnemyPerception.new()
	var profile: PerceptionProfile = _profile()
	var lights: Array[LightSource] = [_torch(Vector2(40.0, 0.0), 400.0)]

	perception.sense(Vector2.ZERO, Vector2.RIGHT, Vector2(40.0, 0.0), profile, _wall(), lights, 0.1)
	assert_vector(perception.get_last_known_position()).is_equal(Vector2(40.0, 0.0))

	# Now past the wall, still lit, still in range, still in the cone.
	perception.sense(
		Vector2.ZERO, Vector2.RIGHT, Vector2(100.0, 0.0), profile, _wall(), lights, 0.1
	)

	assert_bool(perception.is_target_visible()).is_false()
	assert_vector(perception.get_last_known_position()).is_equal(Vector2(40.0, 0.0))


func test_a_creature_never_knows_a_target_it_has_not_perceived() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var dark: Array[LightSource] = []

	for step in 30:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), dark, 0.1
		)

	assert_bool(perception.has_last_known()).is_false()
	assert_float(perception.get_awareness()).is_equal_approx(0.0, 0.001)


# --- Hearing ---------------------------------------------------------------


func test_a_loud_noise_nearby_is_heard() -> void:
	var event: NoiseEvent = NoiseEvent.new(Vector2(60.0, 0.0), 150.0, &"sprint")
	assert_bool(Hearing.is_audible(Vector2.ZERO, event, _profile(), _no_walls())).is_true()


func test_a_quiet_noise_far_away_is_not_heard() -> void:
	var event: NoiseEvent = NoiseEvent.new(Vector2(200.0, 0.0), 70.0, &"walk")
	assert_bool(Hearing.is_audible(Vector2.ZERO, event, _profile(), _no_walls())).is_false()


func test_sprinting_is_heard_through_a_wall_but_walking_is_not() -> void:
	# The tactical point of walking. A wall takes 90 pixels off the radius, so
	# a 150 sprint still carries 60 and a 70 walk carries nothing useful.
	var profile: PerceptionProfile = _profile()
	var listener: Vector2 = Vector2.ZERO
	var sprint: NoiseEvent = NoiseEvent.new(Vector2(100.0, 0.0), 150.0, &"sprint")
	var walk: NoiseEvent = NoiseEvent.new(Vector2(100.0, 0.0), 70.0, &"walk")

	# In the open, both carry.
	assert_bool(Hearing.is_audible(listener, sprint, profile, _no_walls())).is_true()

	# Through a wall at close range, only the sprint does.
	var near_sprint: NoiseEvent = NoiseEvent.new(Vector2(100.0, 0.0), 200.0, &"sprint")
	assert_bool(Hearing.is_audible(listener, near_sprint, profile, _wall())).is_true()
	assert_bool(Hearing.is_audible(listener, walk, profile, _wall())).is_false()


func test_a_wall_takes_a_flat_bite_out_of_loudness() -> void:
	var profile: PerceptionProfile = _profile()
	var event: NoiseEvent = NoiseEvent.new(Vector2(100.0, 0.0), 200.0, &"crash")

	(
		assert_float(Hearing.effective_loudness(Vector2.ZERO, event, profile, _no_walls()))
		. is_equal_approx(200.0, 0.001)
	)
	assert_float(Hearing.effective_loudness(Vector2.ZERO, event, profile, _wall())).is_equal_approx(
		110.0, 0.001
	)


func test_a_sharp_eared_creature_hears_further() -> void:
	var profile: PerceptionProfile = _profile()
	profile.hearing_sensitivity = 2.0
	var event: NoiseEvent = NoiseEvent.new(Vector2(120.0, 0.0), 70.0, &"walk")

	assert_bool(Hearing.is_audible(Vector2.ZERO, event, _profile(), _no_walls())).is_false()
	assert_bool(Hearing.is_audible(Vector2.ZERO, event, profile, _no_walls())).is_true()


func test_a_silent_noise_is_never_heard() -> void:
	var event: NoiseEvent = NoiseEvent.new(Vector2.ZERO, 0.0, &"nothing")
	assert_bool(Hearing.is_audible(Vector2.ZERO, event, _profile(), _no_walls())).is_false()


func test_hearing_records_where_the_sound_was_not_where_the_target_is() -> void:
	# A noise is a snapshot of a place and a moment. A creature that hears you
	# investigates where you were, which is what makes moving after a noise work.
	var perception: EnemyPerception = EnemyPerception.new()
	var event: NoiseEvent = NoiseEvent.new(Vector2(70.0, 0.0), 150.0, &"door")

	perception.hear(Vector2.ZERO, event, _profile(), _no_walls())

	assert_bool(perception.has_last_known()).is_true()
	assert_vector(perception.get_last_known_position()).is_equal(Vector2(70.0, 0.0))
	assert_bool(perception.is_target_visible()).is_false()


func test_a_noise_makes_a_creature_suspicious_not_certain() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	perception.hear(
		Vector2.ZERO, NoiseEvent.new(Vector2(70.0, 0.0), 150.0, &"door"), _profile(), _no_walls()
	)

	assert_float(perception.get_awareness()).is_equal_approx(0.45, 0.001)
	assert_bool(perception.is_alert()).is_false()


# --- Awareness -------------------------------------------------------------


func test_awareness_builds_while_the_target_is_in_sight() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]

	for step in 5:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), lit, 0.1
		)

	assert_float(perception.get_awareness()).is_greater(0.6)
	assert_bool(perception.is_alert()).is_true()


func test_awareness_fades_once_the_target_is_gone() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var profile: PerceptionProfile = _profile()
	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]
	var dark: Array[LightSource] = []

	for step in 5:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), profile, _no_walls(), lit, 0.1
		)
	var peak: float = perception.get_awareness()

	for step in 10:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), profile, _no_walls(), dark, 0.1
		)

	assert_float(perception.get_awareness()).is_less(peak)


func test_a_creature_eventually_forgets_entirely() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var profile: PerceptionProfile = _profile()
	profile.memory_seconds = 2.0
	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]
	var dark: Array[LightSource] = []

	perception.sense(
		Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), profile, _no_walls(), lit, 0.1
	)
	assert_bool(perception.has_last_known()).is_true()

	for step in 30:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), profile, _no_walls(), dark, 0.1
		)

	assert_bool(perception.has_last_known()).is_false()


func test_spotting_and_losing_a_target_are_reported() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var spotted: Array[int] = [0]
	var lost: Array[int] = [0]
	perception.target_spotted.connect(func(_p: Vector2) -> void: spotted[0] += 1)
	perception.target_lost.connect(func(_p: Vector2) -> void: lost[0] += 1)

	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]
	var dark: Array[LightSource] = []

	for step in 3:
		perception.sense(
			Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), lit, 0.1
		)
	assert_int(spotted[0]).is_equal(1)

	perception.sense(
		Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), dark, 0.1
	)
	assert_int(lost[0]).is_equal(1)


func test_reset_forgets_everything() -> void:
	var perception: EnemyPerception = EnemyPerception.new()
	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]
	perception.sense(
		Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), lit, 0.1
	)

	perception.reset()

	assert_bool(perception.has_last_known()).is_false()
	assert_bool(perception.is_target_visible()).is_false()
	assert_float(perception.get_awareness()).is_equal_approx(0.0, 0.001)
