extends GdUnitTestSuite
## One network tick of a delver's walking (decision 0053): the offline rules, with nothing in
## the input taken on trust.

const TICK: float = 1.0 / 30.0

var _movement: MovementProfile = load("res://src/resources/player/default_movement_profile.tres")
var _stamina_profile: StaminaProfile = load(
	"res://src/resources/player/default_stamina_profile.tres"
)


func _run(
	steer: Vector2, sprint: bool, ticks: int, stamina: StaminaPool = null
) -> DelverStep.Result:
	var pool: StaminaPool = stamina if stamina != null else StaminaPool.new(_stamina_profile)
	var velocity: Vector2 = Vector2.ZERO
	var facing: Facing.Direction = Facing.Direction.SOUTH
	var result: DelverStep.Result = null
	for tick in ticks:
		result = DelverStep.step(
			velocity, facing, pool, steer, sprint, _movement, _stamina_profile, TICK
		)
		velocity = result.velocity
		facing = result.facing
	return result


func test_steering_however_long_is_never_faster_than_a_sprint() -> void:
	var sprint_speed: float = _movement.base_speed * _movement.sprint_multiplier
	var honest: DelverStep.Result = _run(Vector2.RIGHT, true, 20)
	var greedy: DelverStep.Result = _run(Vector2(50.0, 0.0), true, 20)
	assert_float(greedy.velocity.length()).is_equal_approx(honest.velocity.length(), 0.001)
	assert_float(greedy.velocity.length()).is_less_equal(sprint_speed + 0.001)


func test_steering_that_is_not_a_number_is_no_steering() -> void:
	for bad: Vector2 in [Vector2(NAN, 0.0), Vector2(INF, 1.0), Vector2(0.0, -INF)]:
		assert_vector(DelverStep.clean_steering(bad)).is_equal(Vector2.ZERO)
	assert_vector(_run(Vector2(NAN, NAN), true, 10).velocity).is_equal(Vector2.ZERO)


func test_sprinting_spends_stamina_and_an_exhausted_delver_cannot() -> void:
	var pool: StaminaPool = StaminaPool.new(_stamina_profile)
	var sprinting: DelverStep.Result = _run(Vector2.RIGHT, true, 30, pool)
	assert_bool(sprinting.sprinting).is_true()
	assert_float(pool.get_current()).is_less(_stamina_profile.capacity)

	var spent: StaminaPool = StaminaPool.new(_stamina_profile)
	spent.drain(_stamina_profile.capacity)
	assert_bool(spent.is_exhausted()).is_true()
	assert_bool(_run(Vector2.RIGHT, true, 1, spent).sprinting).is_false()


func test_a_delver_faces_where_it_steers_and_keeps_facing_when_it_stops() -> void:
	assert_int(_run(Vector2.LEFT, false, 3).facing).is_equal(Facing.Direction.WEST)
	var pool: StaminaPool = StaminaPool.new(_stamina_profile)
	var turned: DelverStep.Result = DelverStep.step(
		Vector2.ZERO,
		Facing.Direction.NORTH,
		pool,
		Vector2.ZERO,
		false,
		_movement,
		_stamina_profile,
		TICK
	)
	assert_int(turned.facing).is_equal(Facing.Direction.NORTH)


func test_stamina_comes_back_exactly_as_it_was_kept() -> void:
	var pool: StaminaPool = StaminaPool.new(_stamina_profile)
	pool.drain(_stamina_profile.capacity)
	pool.tick(0.4)
	var kept: Vector3 = pool.to_vector()
	var other: StaminaPool = StaminaPool.new(_stamina_profile)
	other.from_vector(kept)
	assert_vector(other.to_vector()).is_equal(kept)
	assert_bool(other.is_exhausted()).is_true()
	# Replayed from the same state, the same ticks land in the same place.
	for tick in 20:
		pool.tick(TICK)
		other.tick(TICK)
	assert_vector(other.to_vector()).is_equal(pool.to_vector())
