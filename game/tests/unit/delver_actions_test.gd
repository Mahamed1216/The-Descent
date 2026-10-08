extends GdUnitTestSuite
## What a delver online does with its hands and feet besides walking (decision 0055), by the
## offline rules: a tap swings light and a hold heavy, a swing holds a delver back and drops a guard
## not behind a shield, a guard slows and rules out sprinting, a dodge costs stamina and waits on a
## cooldown, and a stagger cancels everything.

const TICK: float = 1.0 / 30.0
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"

var _movement: MovementProfile = load("res://src/resources/player/default_movement_profile.tres")
var _stamina_profile: StaminaProfile = load(
	"res://src/resources/player/default_stamina_profile.tres"
)


func _armed() -> LoadoutEffects:
	var effects: LoadoutEffects = LoadoutEffects.new()
	effects.weapon = load(SWORD) as WeaponItem
	return effects


func _actions() -> DelverActions:
	return auto_free(DelverActions.new()) as DelverActions


func _held() -> DelverInput:
	var input: DelverInput = auto_free(DelverInput.new()) as DelverInput
	input.scripted = true
	return input


## Runs [param ticks] ticks of [param input] as it is.
func _run(
	actions: DelverActions,
	input: DelverInput,
	effects: LoadoutEffects,
	stamina: StaminaPool,
	ticks: int,
	able: bool = true
) -> DelverActions.Step:
	var step: DelverActions.Step = null
	for tick in ticks:
		step = actions.tick(
			input, Vector2.DOWN, effects, stamina, _movement, _stamina_profile, TICK, able
		)
	return step


func test_a_tap_swings_light_and_a_hold_heavy_each_once() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	var sword: WeaponItem = load(SWORD) as WeaponItem
	input.attack = true
	_run(actions, input, _armed(), stamina, 1)
	input.attack = false
	_run(actions, input, _armed(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.LIGHT)
	assert_int(actions.swing_id).is_equal(1)
	assert_object(actions.current_attack(_armed())).is_same(sword.light)
	# It runs its length and ends.
	_run(actions, input, _armed(), stamina, ceili(sword.light.total_duration() / TICK) + 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.NONE)

	input.attack = true
	_run(actions, input, _armed(), stamina, ceili(sword.heavy_hold_time / TICK) + 1)
	input.attack = false
	_run(actions, input, _armed(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.HEAVY)
	assert_int(actions.swing_id).is_equal(2)


func test_a_swing_holds_a_delver_back_and_drops_the_guard() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	input.block = true
	var guarding: DelverActions.Step = _run(actions, input, _armed(), stamina, 2)
	assert_bool(actions.guard_up).is_true()
	assert_bool(guarding.may_sprint).is_false()
	assert_float(guarding.throttle).is_less(1.0)

	input.attack = true
	_run(actions, input, _armed(), stamina, 1)
	input.attack = false
	var swinging: DelverActions.Step = _run(actions, input, _armed(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.LIGHT)
	assert_bool(actions.guard_up).is_false()
	assert_float(swinging.throttle).is_equal_approx(_armed().weapon.attack_move_multiplier, 0.001)
	assert_bool(swinging.may_sprint).is_false()


func test_without_stamina_nothing_swings() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	stamina.drain(_stamina_profile.capacity)
	input.attack = true
	_run(actions, input, _armed(), stamina, 1)
	input.attack = false
	_run(actions, input, _armed(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.NONE)
	assert_int(actions.swing_id).is_equal(0)


func test_a_dodge_is_bought_once_a_press_and_waits_on_its_cooldown() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	input.steer = Vector2.RIGHT
	input.ask_dodge()
	var step: DelverActions.Step = _run(actions, input, _armed(), stamina, 1)
	assert_bool(step.dodging).is_true()
	assert_vector(step.dodge_velocity.normalized()).is_equal_approx(
		Vector2.RIGHT, Vector2.ONE * 0.01
	)
	assert_float(stamina.get_current()).is_less(_stamina_profile.capacity)
	# The same press is not a second dodge, and another inside the cooldown is refused.
	_run(actions, input, _armed(), stamina, ceili(_movement.dodge_duration / TICK) + 1)
	input.ask_dodge()
	var early: DelverActions.Step = _run(actions, input, _armed(), stamina, 1)
	assert_vector(early.dodge_velocity).is_equal(Vector2.ZERO)


func test_a_stagger_cancels_everything_and_holds_the_delver_still() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	input.attack = true
	_run(actions, input, _armed(), stamina, 1)
	input.attack = false
	_run(actions, input, _armed(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.LIGHT)
	var rocked: DelverActions.Step = _run(actions, input, _armed(), stamina, 1, false)
	assert_int(actions.swing).is_equal(DelverActions.Swing.NONE)
	assert_float(rocked.throttle).is_equal(0.0)
	assert_bool(rocked.may_sprint).is_false()


func test_unarmed_a_delver_does_not_swing_at_all() -> void:
	var actions: DelverActions = _actions()
	var input: DelverInput = _held()
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	input.attack = true
	_run(actions, input, LoadoutEffects.new(), stamina, 1)
	input.attack = false
	_run(actions, input, LoadoutEffects.new(), stamina, 1)
	assert_int(actions.swing).is_equal(DelverActions.Swing.NONE)
	assert_float(stamina.get_current()).is_equal_approx(_stamina_profile.capacity, 0.001)
