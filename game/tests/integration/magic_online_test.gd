extends GdUnitTestSuite
## Magic online (decision 0071): a focus cast by the online rules pays its mana up front, is done
## after its cast time, and is broken by a stagger for half; meditation brings mana back fast,
## raises no guard, and a blow breaks it; the instance server lands each cast once, on the floor
## among its walls; what it decides about mana reaches the rollback by tick; and a wisp is shown
## to those who see it and drawn on a player's machine.

const TICK: float = 1.0 / 30.0
const ASH_STAFF: String = "res://src/resources/items/weapons/ash_staff.tres"
const RIME_STAFF: String = "res://src/resources/items/weapons/rime_staff.tres"
const SKELETON: String = "res://src/resources/enemies/skeleton_warrior.tres"

var _movement: MovementProfile = load("res://src/resources/player/default_movement_profile.tres")
var _stamina_profile: StaminaProfile = load(
	"res://src/resources/player/default_stamina_profile.tres"
)


func _holding(path: String) -> LoadoutEffects:
	var effects: LoadoutEffects = LoadoutEffects.new()
	effects.weapon = load(path) as WeaponItem
	return effects


func _scripted_input() -> DelverInput:
	var input: DelverInput = auto_free(DelverInput.new())
	input.scripted = true
	return input


func _run(
	actions: DelverActions,
	input: DelverInput,
	effects: LoadoutEffects,
	mana: ManaPool,
	ticks: int,
	able: bool = true,
	lit: bool = false
) -> DelverActions.Step:
	var stamina: StaminaPool = StaminaPool.new(_stamina_profile)
	var step: DelverActions.Step = null
	for tick in ticks:
		step = actions.tick(
			input,
			Vector2.DOWN,
			effects,
			stamina,
			_movement,
			_stamina_profile,
			TICK,
			able,
			mana,
			lit
		)
	return step


func _tap(
	actions: DelverActions, input: DelverInput, effects: LoadoutEffects, mana: ManaPool
) -> void:
	input.attack = true
	_run(actions, input, effects, mana, 1)
	input.attack = false
	_run(actions, input, effects, mana, 1)


func _floor() -> InstanceFloor:
	var built: InstanceFloor = auto_free(InstanceFloor.new()) as InstanceFloor
	add_child(built)
	assert_str(built.build(4242, 1, 0, true, 6)).is_empty()
	return built


func _delver(built: InstanceFloor, path: String) -> NetDelver:
	var delver: NetDelver = auto_free(load("res://src/scenes/net/net_delver.tscn").instantiate())
	delver.peer_id = multiplayer.get_unique_id()
	delver.account_id = "acct-7"
	delver.position = built.entrances[0]
	delver.set_meta(VisibilityController.SCOPE, built.visibility)
	delver.set_meta(NoiseBus.SCOPE, built.bus)
	delver.equip(_holding(path))
	delver.mana.set_capacity(100.0)
	add_child(delver)
	return delver


## Lands, on the server, the spell [param index] of the focus in [param delver]'s hand as cast
## number [param number].
func _land(delver: NetDelver, index: int, number: int) -> void:
	var actions: DelverActions = delver.get_node("Actions")
	actions.cast_done_spell = index
	actions.cast_done_id = number
	delver.after_ticks(TICK)


func test_a_tap_with_a_focus_pays_up_front_and_the_cast_is_done_after_its_time() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = _scripted_input()
	var mana: ManaPool = ManaPool.new(100.0)
	var staff: LoadoutEffects = _holding(ASH_STAFF)
	_tap(actions, input, staff, mana)
	assert_int(actions.cast_spell).is_equal(0)
	assert_float(mana.get_current()).is_equal(92.0)
	var step: DelverActions.Step = _run(actions, input, staff, mana, 1)
	# Casting slows the caster.
	assert_float(step.throttle).is_equal_approx(staff.weapon.attack_move_multiplier, 0.001)
	_run(actions, input, staff, mana, 10)
	assert_int(actions.cast_spell).is_equal(-1)
	assert_int(actions.cast_done_id).is_equal(1)
	assert_int(actions.cast_done_spell).is_equal(0)


func test_the_spell_chosen_is_the_input_s_counted_round_and_the_mana_must_be_there() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = _scripted_input()
	var mana: ManaPool = ManaPool.new(15.0)
	input.spell = 5
	_tap(actions, input, _holding(ASH_STAFF), mana)
	# The sixth of three is the third: Ward, which costs more than there is.
	assert_int(actions.cast_spell).is_equal(-1)
	assert_float(mana.get_current()).is_equal(15.0)
	input.spell = 1
	_tap(actions, input, _holding(ASH_STAFF), mana)
	assert_int(actions.cast_spell).is_equal(1)
	assert_float(mana.get_current()).is_equal(3.0)


func test_a_stagger_breaks_a_cast_for_half_its_mana() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = _scripted_input()
	var mana: ManaPool = ManaPool.new(100.0)
	var staff: LoadoutEffects = _holding(ASH_STAFF)
	input.spell = 1
	_tap(actions, input, staff, mana)
	assert_float(mana.get_current()).is_equal(88.0)
	_run(actions, input, staff, mana, 1, false)
	assert_int(actions.cast_spell).is_equal(-1)
	assert_float(mana.get_current()).is_equal(94.0)
	assert_int(actions.cast_done_id).is_equal(0)


func test_frost_nova_waits_before_it_can_be_cast_again() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = _scripted_input()
	var mana: ManaPool = ManaPool.new(200.0)
	var rime: LoadoutEffects = _holding(RIME_STAFF)
	_tap(actions, input, rime, mana)
	_run(actions, input, rime, mana, 30)
	assert_int(actions.cast_done_id).is_equal(1)
	_tap(actions, input, rime, mana)
	assert_int(actions.cast_spell).is_equal(-1)
	# Another of its spells is not kept waiting.
	input.spell = 1
	_tap(actions, input, rime, mana)
	assert_int(actions.cast_spell).is_equal(1)


func test_meditating_brings_mana_back_fast_raises_no_guard_and_a_blow_breaks_it() -> void:
	var actions: DelverActions = auto_free(DelverActions.new())
	var input: DelverInput = _scripted_input()
	var mana: ManaPool = ManaPool.new(100.0)
	var staff: LoadoutEffects = _holding(ASH_STAFF)
	mana.try_spend(60.0)
	input.meditate = true
	input.block = true
	var step: DelverActions.Step = _run(actions, input, staff, mana, 30)
	assert_bool(actions.meditating).is_true()
	assert_bool(actions.guard_up).is_false()
	assert_float(step.throttle).is_equal(0.0)
	assert_float(mana.get_current()).is_greater(48.0)
	actions.break_meditation()
	_run(actions, input, staff, mana, 5)
	assert_bool(actions.meditating).is_false()
	input.meditate = false
	_run(actions, input, staff, mana, 1)
	input.meditate = true
	_run(actions, input, staff, mana, 1)
	assert_bool(actions.meditating).is_true()
	# Not with a light burning in hand.
	_run(actions, input, staff, mana, 1, true, true)
	assert_bool(actions.meditating).is_false()


func test_the_server_lands_each_cast_once_on_the_floor_among_its_walls() -> void:
	var built: InstanceFloor = _floor()
	var delver: NetDelver = _delver(built, ASH_STAFF)
	await get_tree().process_frame
	delver.get_input().aim = Vector2(0.0, 2.0)
	# Spark: a bolt on the floor, the way they aim, said to be theirs.
	_land(delver, 0, 1)
	var bolts: Array[Node] = built.find_children("*", "Bolt", true, false)
	assert_int(bolts.size()).is_equal(1)
	assert_vector((bolts[0] as Bolt).direction).is_equal_approx(Vector2.DOWN, Vector2(0.001, 0.001))
	assert_str((bolts[0] as Bolt).packet.source).is_equal("player:acct-7")
	# Landed once.
	delver.after_ticks(TICK)
	assert_int(built.find_children("*", "Bolt", true, false).size()).is_equal(1)
	# Wisp Light: a wisp on the floor, shown to those who see it by what it lights.
	_land(delver, 1, 2)
	var wisps: Array[Node] = built.find_children("*", "Wisp", true, false)
	assert_int(wisps.size()).is_equal(1)
	built.watch_bolts()
	built.things.refresh()
	var shown: SightLedger.Thing = null
	for thing in built.things.things:
		if thing.kind == SightLedger.WISP:
			shown = thing
	assert_object(shown).is_not_null()
	assert_object(shown.light).is_not_null()
	assert_float(float(shown.state["r"])).is_equal(200.0)
	# Ward: raised about the caster.
	_land(delver, 2, 3)
	assert_bool(delver.get_combatant().barrier.is_up()).is_true()


func test_the_server_s_frost_nova_slows_a_creature_near() -> void:
	var built: InstanceFloor = _floor()
	var delver: NetDelver = _delver(built, RIME_STAFF)
	var skeleton: Enemy = auto_free(load("res://src/scenes/enemies/enemy.tscn").instantiate())
	skeleton.definition = load(SKELETON)
	built.add_child(skeleton)
	skeleton.global_position = built.entrances[0] + Vector2(40.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_land(delver, 0, 1)
	assert_bool(skeleton.snare.is_held()).is_true()


func test_what_the_server_decides_of_mana_and_slows_reaches_the_rollback_by_tick() -> void:
	var built: InstanceFloor = _floor()
	var delver: NetDelver = _delver(built, ASH_STAFF)
	await get_tree().process_frame
	delver.mana.try_spend(70.0)
	delver.take_effect(40, &"mana", 50.0)
	delver._rollback_tick(TICK, 40, true)
	assert_float(delver.mana.get_current()).is_equal_approx(80.0, 0.5)
	# A blow holds returning mana back from the tick it landed: past the delay it would be coming
	# back, and it stops.
	delver.mana.try_spend(20.0)
	delver.mana.tick(5.0)
	var before: float = delver.mana.get_current()
	delver.take_effect(41, &"rest", 0.0)
	delver._rollback_tick(TICK, 41, true)
	delver._rollback_tick(TICK, 42, true)
	assert_float(delver.mana.get_current()).is_equal_approx(before, 0.01)
	# A slow of thirty ticks leaving four tenths of speed, as a nova's blow is written down.
	delver.take_effect(50, &"snare", 30.4)
	assert_int(delver._snare_until).is_equal(80)
	assert_float(delver._snare_keeps).is_equal_approx(0.4, 0.001)


func test_a_player_s_machine_draws_a_wisp_it_is_shown() -> void:
	var seen: SeenThings = auto_free(SeenThings.new())
	add_child(seen)
	(
		seen
		. appear(
			[
				{
					"id": 21,
					"kind": "wisp",
					"state": {"x": 30.0, "y": 40.0, "r": 200.0, "c": Color(0.7, 0.8, 1.0)},
				}
			]
		)
	)
	var wisp: Wisp = seen.get_thing(21) as Wisp
	assert_object(wisp).is_not_null()
	assert_float(wisp.light.radius).is_equal(200.0)
	assert_vector(wisp.position).is_equal(Vector2(30.0, 40.0))
	# It burns until the server says it is gone, however long that is.
	for frame in 5:
		await get_tree().process_frame
	assert_bool(is_instance_valid(wisp)).is_true()
	seen.vanish(PackedInt32Array([21]))
	assert_object(seen.get_thing(21)).is_null()
