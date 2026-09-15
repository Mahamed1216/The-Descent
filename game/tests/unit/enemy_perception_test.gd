extends GdUnitTestSuite
## The "no impossible information" tests.
##
## The Phase 4 acceptance criterion is that a player can use darkness and doors
## without enemies receiving information they should not have. These assert that
## directly: a creature's knowledge goes stale the moment it stops perceiving,
## and nothing else can update it.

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


# --- Sight -----------------------------------------------------------------


func test_an_unlit_target_is_not_seen() -> void:
	var dark: Array[LightSource] = []
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), dark
			)
		)
		. is_false()
	)


func test_a_lit_target_is_seen() -> void:
	var lit: Array[LightSource] = [_torch(Vector2(50.0, 0.0))]
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(50.0, 0.0), _profile(), _no_walls(), lit
			)
		)
		. is_true()
	)


func test_dark_sight_reveals_a_target_standing_close() -> void:
	# Standing in the dark helps, but it does not make a player untouchable.
	var profile: PerceptionProfile = _profile()
	profile.dark_sight_range = 40.0
	var dark: Array[LightSource] = []

	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(25.0, 0.0), profile, _no_walls(), dark
			)
		)
		. is_true()
	)
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(90.0, 0.0), profile, _no_walls(), dark
			)
		)
		. is_false()
	)


func test_a_target_outside_the_cone_is_not_seen() -> void:
	var lit: Array[LightSource] = [_torch(Vector2(-50.0, 0.0))]
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(-50.0, 0.0), _profile(), _no_walls(), lit
			)
		)
		. is_false()
	)


func test_a_target_beyond_sight_range_is_not_seen() -> void:
	var lit: Array[LightSource] = [_torch(Vector2(400.0, 0.0), 600.0)]
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(400.0, 0.0), _profile(), _no_walls(), lit
			)
		)
		. is_false()
	)


func test_a_wall_blocks_sight_of_a_lit_target() -> void:
	var lit: Array[LightSource] = [_torch(Vector2(100.0, 0.0), 400.0)]
	(
		assert_bool(
			Sight.can_see(
				Vector2.ZERO, Vector2.RIGHT, Vector2(100.0, 0.0), _profile(), _wall(), lit
			)
		)
		. is_false()
	)


func test_a_creature_sees_what_the_player_would_see() -> void:
	# A creature that could see what a player cannot would be receiving
	# impossible information, so both use the same four rules.
	var lights: Array[LightSource] = [_torch(Vector2(100.0, 0.0), 400.0)]
	var target: Vector2 = Vector2(100.0, 0.0)

	var field: VisionField = VisionField.new()
	var vision: VisionProfile = VisionProfile.new()
	vision.view_distance = 200.0
	vision.dark_vision_radius = 0.0
	field.update(Vector2.ZERO, vision, _wall(), lights)

	assert_bool(field.is_point_visible(target)).is_false()
	(
		assert_bool(Sight.can_see(Vector2.ZERO, Vector2.RIGHT, target, _profile(), _wall(), lights))
		. is_false()
	)
