extends GdUnitTestSuite
## Proves an item's roll reaches the blow it lands.
##
## Phase 5 rolls quality, affixes and condition into ItemStats.damage_scale and
## tests that arithmetic thoroughly. None of it reached combat: the player swung
## the AttackDefinition's raw damage, so a Legendary sword hit exactly as hard as
## a ruined one and the whole rarity ladder was decoration.
##
## One runner per test throughout, re-armed between swings. Two live runners
## silently abort the whole suite, which is how earlier phases came to report
## six passing cases out of eighteen.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const DUMMY_SCENE: String = "res://src/scenes/combat/practice_dummy.tscn"
const SWORD: String = "res://src/resources/items/weapons/iron_sword.tres"

var _runner: GdUnitSceneRunner
var _player: Player


func before_test() -> void:
	RunState.reset()
	RunState.start_run(90)
	_runner = scene_runner(PLAYER_SCENE)
	_runner.simulate_frames(1)
	_player = _runner.scene()


func after_test() -> void:
	RunState.reset()


## Puts a weapon of a chosen quality in the player's hand, through equipment.
func _arm(path: String, quality: float, condition: float = 1.0) -> void:
	var item: ItemInstance = ItemInstance.new(load(path))
	item.quality = quality
	item.set_condition(condition)
	item.mark_dirty()
	_player.get_node("Equipment").get_loadout().equip(ItemSlot.Slot.WEAPON, item)


## Damage one light swing takes off a fresh dummy, with the given weapon.
##
## The dummy is replaced each time rather than healed, so a lingering target
## cannot absorb the next measurement.
func _swing_damage(quality: float, condition: float = 1.0, path: String = SWORD) -> float:
	_arm(path, quality, condition)
	_player.get_stamina().restore(1000.0)

	var dummy: PracticeDummy = load(DUMMY_SCENE).instantiate()
	_player.get_parent().add_child(dummy)
	dummy.global_position = _player.global_position + Vector2(0.0, 32.0)
	dummy.facing = Vector2.UP
	await _runner.simulate_frames(2)

	var health: HealthPool = dummy.get_combatant().get_health()
	var before: float = health.get_current()

	_runner.simulate_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	# Long enough for the swing to land whatever the frame rate: thirty frames sixteen milliseconds
	# apart. Thirty frames alone could end before it did on an idle machine.
	await _runner.simulate_frames(30, 16)

	var taken: float = before - health.get_current()
	dummy.queue_free()
	await _runner.simulate_frames(2)
	return taken


func test_a_swing_lands_at_all() -> void:
	# Guards the rest of the suite: every comparison below is meaningless if the
	# swing never connects.
	assert_float(await _swing_damage(1.0)).is_greater(0.0)


func test_a_better_rolled_weapon_hits_harder() -> void:
	var poor: float = await _swing_damage(0.0)
	var superb: float = await _swing_damage(1.0)

	(
		assert_float(superb)
		. override_failure_message(
			"a superb sword hit for exactly what a poor one did: the roll never reached the blow"
		)
		. is_greater(poor)
	)


func test_a_worn_out_weapon_hits_softer_than_a_pristine_one() -> void:
	var pristine: float = await _swing_damage(0.5, 1.0)
	var ruined: float = await _swing_damage(0.5, 0.05)

	(
		assert_float(ruined)
		. override_failure_message("condition made no difference to what a blow took off")
		. is_less(pristine)
	)


func test_a_ruined_weapon_still_does_something() -> void:
	# Broken is a penalty, not a disarm. A weapon that stopped working would make
	# condition a cliff rather than a cost.
	assert_float(await _swing_damage(0.5, 0.0)).is_greater(0.0)
