extends GdUnitTestSuite
## Guards locomotion, including the roadmap requirement that movement stays
## deliberate at stable frame rates.


func _profile() -> MovementProfile:
	var profile: MovementProfile = MovementProfile.new()
	profile.base_speed = 60.0
	profile.sprint_multiplier = 1.5
	profile.acceleration_rate = 14.0
	profile.friction_rate = 18.0
	profile.stop_threshold = 3.0
	profile.encumbered_speed_multiplier = 0.5
	profile.overload_penalty = 2.0
	profile.dodge_speed = 200.0
	profile.dodge_duration = 0.2
	profile.dodge_cooldown = 0.4
	profile.dodge_friction_rate = 4.0
	return profile


## Integrates position for [param seconds] at a fixed step, so two frame rates
## can be compared over the same simulated duration.
func _simulate(steps: int, step: float, sprinting: bool = false) -> Dictionary:
	var profile: MovementProfile = _profile()
	var velocity: Vector2 = Vector2.ZERO
	var position: Vector2 = Vector2.ZERO
	for i in steps:
		velocity = MovementSolver.solve(velocity, Vector2.RIGHT, profile, sprinting, 0.0, step)
		position += velocity * step
	return {"velocity": velocity, "position": position}


func test_acceleration_builds_towards_top_speed() -> void:
	var profile: MovementProfile = _profile()
	var velocity: Vector2 = Vector2.ZERO

	velocity = MovementSolver.solve(velocity, Vector2.RIGHT, profile, false, 0.0, 1.0 / 60.0)
	var after_one_frame: float = velocity.length()
	# Movement is deliberate: one frame must not reach full speed.
	assert_float(after_one_frame).is_greater(0.0)
	assert_float(after_one_frame).is_less(profile.base_speed * 0.5)

	for i in 120:
		velocity = MovementSolver.solve(velocity, Vector2.RIGHT, profile, false, 0.0, 1.0 / 60.0)
	assert_float(velocity.length()).is_equal_approx(profile.base_speed, 0.5)


func test_friction_brings_the_actor_to_a_full_stop() -> void:
	var profile: MovementProfile = _profile()
	var velocity: Vector2 = Vector2.RIGHT * profile.base_speed

	for i in 180:
		velocity = MovementSolver.solve(velocity, Vector2.ZERO, profile, false, 0.0, 1.0 / 60.0)

	# Exactly zero, not merely small: the stop threshold must have engaged.
	assert_vector(velocity).is_equal(Vector2.ZERO)


func test_movement_is_frame_rate_independent() -> void:
	# One simulated second at 60 fps against the same second at 240 fps.
	var at_60: Dictionary = _simulate(60, 1.0 / 60.0)
	var at_240: Dictionary = _simulate(240, 1.0 / 240.0)

	var velocity_60: Vector2 = at_60["velocity"]
	var velocity_240: Vector2 = at_240["velocity"]
	assert_float(velocity_60.length()).is_equal_approx(velocity_240.length(), 0.01)

	# Integrated distance may differ slightly by integration error, but not by
	# an amount a player could feel.
	var position_60: Vector2 = at_60["position"]
	var position_240: Vector2 = at_240["position"]
	assert_float(position_60.x).is_equal_approx(position_240.x, 0.5)


func test_a_single_large_step_matches_many_small_ones() -> void:
	var profile: MovementProfile = _profile()
	var stepped: Vector2 = Vector2.ZERO
	for i in 10:
		stepped = MovementSolver.solve(stepped, Vector2.RIGHT, profile, false, 0.0, 0.01)
	var single: Vector2 = MovementSolver.solve(
		Vector2.ZERO, Vector2.RIGHT, profile, false, 0.0, 0.1
	)
	assert_float(stepped.length()).is_equal_approx(single.length(), 0.001)


func test_diagonal_movement_is_not_faster_than_cardinal() -> void:
	var profile: MovementProfile = _profile()
	var cardinal: Vector2 = Vector2.ZERO
	var diagonal: Vector2 = Vector2.ZERO
	for i in 180:
		cardinal = MovementSolver.solve(cardinal, Vector2.RIGHT, profile, false, 0.0, 1.0 / 60.0)
		# Both keys held, which is a vector of length sqrt(2) before clamping.
		diagonal = MovementSolver.solve(
			diagonal, Vector2(1.0, 1.0), profile, false, 0.0, 1.0 / 60.0
		)
	assert_float(diagonal.length()).is_equal_approx(cardinal.length(), 0.01)


func test_analogue_input_below_full_tilt_is_preserved() -> void:
	# A half tilted stick should walk, not run.
	assert_vector(MovementSolver.clamp_input(Vector2(0.5, 0.0))).is_equal(Vector2(0.5, 0.0))
	assert_float(MovementSolver.clamp_input(Vector2(3.0, 0.0)).length()).is_equal_approx(1.0, 0.001)


func test_sprinting_raises_top_speed_by_the_multiplier() -> void:
	var profile: MovementProfile = _profile()
	assert_float(MovementSolver.target_speed(profile, true, 0.0)).is_equal_approx(90.0, 0.001)
	assert_float(MovementSolver.target_speed(profile, false, 0.0)).is_equal_approx(60.0, 0.001)


func test_carrying_weight_slows_the_actor() -> void:
	var profile: MovementProfile = _profile()
	var empty: float = MovementSolver.target_speed(profile, false, 0.0)
	var half: float = MovementSolver.target_speed(profile, false, 0.5)
	var full: float = MovementSolver.target_speed(profile, false, 1.0)

	assert_float(empty).is_equal_approx(60.0, 0.001)
	assert_float(full).is_equal_approx(30.0, 0.001)
	assert_float(half).is_between(full, empty)


func test_equipment_scales_speed_independently_of_weight() -> void:
	# Plate is slow to move in even with an empty bag, which is the difference
	# between armour being a decision and armour being a ladder.
	var profile: MovementProfile = _profile()
	assert_float(MovementSolver.target_speed(profile, false, 0.0, 0.5)).is_equal_approx(30.0, 0.001)
	assert_float(MovementSolver.target_speed(profile, false, 0.0, 0.0)).is_equal_approx(0.0, 0.001)


func test_a_speed_bonus_survives_the_input_clamp() -> void:
	# The trap this guards against: scaling the steering vector instead of the
	# speed looks right for heavy armour and silently loses every bonus, because
	# clamp_input normalises anything longer than one unit back to one. Light
	# armour would then be exactly as fast as no armour and no test would notice.
	var profile: MovementProfile = _profile()
	var neutral: Vector2 = MovementSolver.solve(
		Vector2.ZERO, Vector2.RIGHT, profile, false, 0.0, 1.0
	)
	var boosted: Vector2 = MovementSolver.solve(
		Vector2.ZERO, Vector2.RIGHT, profile, false, 0.0, 1.0, 1.25
	)

	assert_float(boosted.length()).is_greater(neutral.length())


func test_overloading_is_punished_beyond_the_normal_curve() -> void:
	var profile: MovementProfile = _profile()
	var full: float = MovementSolver.target_speed(profile, false, 1.0)
	var overloaded: float = MovementSolver.target_speed(profile, false, 2.0)
	assert_float(overloaded).is_less(full * 0.5)
	assert_float(overloaded).is_greater(0.0)


func test_negative_load_is_treated_as_empty() -> void:
	var profile: MovementProfile = _profile()
	assert_float(MovementSolver.load_multiplier(profile, -5.0)).is_equal_approx(1.0, 0.001)


func test_dodge_momentum_decays_towards_zero() -> void:
	var profile: MovementProfile = _profile()
	var velocity: Vector2 = Vector2.RIGHT * profile.dodge_speed
	var start: float = velocity.length()

	for i in 12:
		velocity = MovementSolver.solve_dodge(velocity, profile, 1.0 / 60.0)

	assert_float(velocity.length()).is_less(start)
	assert_float(velocity.length()).is_greater(0.0)
	# The dodge commits to its direction rather than curving.
	assert_float(velocity.normalized().x).is_equal_approx(1.0, 0.001)


func test_approach_with_a_zero_rate_does_not_move() -> void:
	var start: Vector2 = Vector2(10.0, 5.0)
	assert_vector(MovementSolver.approach(start, Vector2.ZERO, 0.0, 0.5)).is_equal(start)
