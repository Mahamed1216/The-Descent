extends GdUnitTestSuite
## The delver after the owner's playtest: a third more health, and a strike from behind a
## raised shield that keeps the guard up for a share of the blow.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const DUMMY_SCENE: String = "res://src/scenes/combat/practice_dummy.tscn"


func _runner() -> GdUnitSceneRunner:
	var runner: GdUnitSceneRunner = scene_runner(PLAYER_SCENE)
	runner.simulate_frames(1)
	return runner


## Runs frames until [param predicate] holds, or gives up after [param limit]; see
## `player_combat_test.gd` for why a fixed wait is not enough.
func _until(runner: GdUnitSceneRunner, predicate: Callable, limit: int = 40) -> void:
	for i in limit:
		if predicate.call():
			return
		await runner.simulate_frames(1)


## Puts [param shield] in the off hand of the player [param runner] drives.
func _shielded(runner: GdUnitSceneRunner, shield: StringName) -> Player:
	var player: Player = runner.scene()
	var definition: ItemDefinition = Profile.get_catalogue().find_definition(shield)
	player.get_node("Equipment").get_loadout().equip(
		ItemSlot.Slot.OFFHAND, ItemInstance.new(definition)
	)
	return player


## Places a dummy in front of the player, who faces south by default.
func _dummy_in_front(player: Player) -> PracticeDummy:
	var dummy: PracticeDummy = auto_free(load(DUMMY_SCENE).instantiate())
	player.get_parent().add_child(dummy)
	dummy.global_position = player.global_position + Vector2(0.0, 32.0)
	dummy.facing = Vector2.UP
	return dummy


func test_the_delver_can_take_a_third_more_than_they_once_could() -> void:
	# The owner's playtest asked for thirty per cent more health than the first hundred.
	var player: Player = _runner().scene()
	assert_float(player.get_combatant().get_health().get_capacity()).is_equal(130.0)


func test_behind_a_shield_a_swing_keeps_the_guard_up() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = _shielded(runner, &"grave_shield")

	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _until(runner, func() -> bool: return player.is_attacking())

	assert_bool(player.is_attacking()).is_true()
	assert_bool(player.is_guarding()).is_true()
	await _until(runner, func() -> bool: return not player.is_attacking(), 120)
	# Still held, the guard is still up once the strike is done.
	assert_bool(player.is_guarding()).is_true()


func test_a_strike_from_behind_a_shield_lands_the_shield_s_share_of_a_light_one() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = _shielded(runner, &"grave_shield")
	var dummy: PracticeDummy = _dummy_in_front(player)
	var health: HealthPool = dummy.get_combatant().get_health()

	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await runner.simulate_frames(35)
	var open: float = health.get_capacity() - health.get_current()

	health.heal(health.get_capacity())
	player.get_stamina().restore(100.0)
	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _until(runner, func() -> bool: return player.is_attacking())
	await _until(runner, func() -> bool: return not player.is_attacking(), 120)
	var guarded: float = health.get_capacity() - health.get_current()

	assert_float(open).is_greater(0.0)
	assert_float(guarded).is_greater(0.0)
	assert_float(guarded / open).is_equal_approx(player.shield.guarded_strike_share, 0.01)


func test_mid_strike_the_shield_still_turns_a_blow_from_the_front() -> void:
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = _shielded(runner, &"grave_shield")
	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	# Past the parry window the raise opened, so the blow is blocked rather than parried.
	await runner.simulate_frames(20, 30)
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _until(runner, func() -> bool: return player.is_attacking())

	var packet: DamagePacket = DamagePacket.new(20.0, DamageType.Kind.SLASH, 5.0)
	packet.origin = player.global_position + Vector2(0.0, 40.0)
	var outcome: DefenceOutcome = player.receive_attack(packet)

	assert_bool(player.is_attacking()).is_true()
	assert_int(outcome.kind).is_equal(DefenceOutcome.Kind.BLOCKED)


func test_without_a_shield_the_guard_still_drops_to_swing() -> void:
	# A weapon cannot be in two places at once; only a shield in the other hand can stay up.
	var runner: GdUnitSceneRunner = _runner()
	var player: Player = runner.scene()
	assert_object(player.shield).is_null()
	runner.simulate_mouse_button_press(MOUSE_BUTTON_RIGHT)
	await _until(runner, func() -> bool: return player.is_guarding())
	runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	await _until(runner, func() -> bool: return player.is_attacking())
	assert_bool(player.is_guarding()).is_false()


func test_every_shield_strikes_for_less_than_an_open_swing() -> void:
	for id: StringName in [&"grave_shield", &"bone_buckler"]:
		var shield: ShieldItem = Profile.get_catalogue().find_definition(id) as ShieldItem
		assert_float(shield.guarded_strike_share).is_greater(0.0)
		assert_float(shield.guarded_strike_share).is_less(1.0)
