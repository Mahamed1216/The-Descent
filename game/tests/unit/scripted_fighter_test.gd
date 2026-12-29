extends GdUnitTestSuite
## The scripted fighter (Phase 13 playtest pass): it fights the nearest creature the way what is
## held is fought with, filling the delver's input as a keyboard would; and the scripted player's
## aim, spell, fight and await steps.

const STEP: float = 1.0 / 30.0


func _delver(weapon_path: String, shield_path: String = "") -> NetDelver:
	var delver: NetDelver = auto_free(load("res://src/scenes/net/net_delver.tscn").instantiate())
	var worn: Loadout = Loadout.new()
	worn.equip(ItemSlot.Slot.WEAPON, ItemInstance.new(load(weapon_path)))
	if not shield_path.is_empty():
		worn.equip(ItemSlot.Slot.OFFHAND, ItemInstance.new(load(shield_path)))
	delver.equip(LoadoutEffects.of(worn, 0.0))
	delver.mana.set_capacity(100.0)
	add_child(delver)
	return delver


## Steps [param fighter] for [param seconds] against a creature at [param target], answering
## whether the attack key was held at any moment.
func _run(fighter: ScriptedFighter, delver: NetDelver, target: Vector2, seconds: float) -> bool:
	var held: bool = false
	var time: float = 0.0
	while time < seconds:
		fighter.step(STEP, delver, delver.get_input(), target)
		held = held or delver.get_input().attack
		time += STEP
	return held


func test_a_bow_backs_off_from_what_is_close_and_draws_at_what_is_far() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/hunting_bow.tres")
	var fighter: ScriptedFighter = ScriptedFighter.new()
	fighter.begin(10.0)
	fighter.step(STEP, delver, delver.get_input(), Vector2(60.0, 0.0))
	# Too close: away from it.
	assert_float(delver.get_input().steer.x).is_less(0.0)
	var other: ScriptedFighter = ScriptedFighter.new()
	other.begin(10.0)
	assert_bool(_run(other, delver, Vector2(250.0, 0.0), 0.5)).is_true()
	# Aimed at it.
	assert_vector(delver.get_input().aim).is_equal_approx(Vector2.RIGHT, Vector2(0.01, 0.01))


func test_a_focus_wards_when_something_closes_and_casts_sparks_at_range() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/ash_staff.tres")
	var fighter: ScriptedFighter = ScriptedFighter.new()
	fighter.begin(10.0)
	fighter.step(STEP, delver, delver.get_input(), Vector2(100.0, 0.0))
	assert_int(delver.get_input().spell).is_equal(ScriptedFighter.WARD)
	var far: ScriptedFighter = ScriptedFighter.new()
	far.begin(10.0)
	far.step(STEP, delver, delver.get_input(), Vector2(220.0, 0.0))
	assert_int(delver.get_input().spell).is_equal(ScriptedFighter.SPARK)
	assert_bool(delver.get_input().attack).is_true()


func test_a_focus_out_of_mana_asks_for_a_mana_draught_once() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/ash_staff.tres")
	delver.mana.try_spend(delver.mana.get_current())
	var fighter: ScriptedFighter = ScriptedFighter.new()
	var asked: Array[String] = []
	fighter.drink_wanted.connect(func(kind: String) -> void: asked.append(kind))
	fighter.begin(10.0)
	_run(fighter, delver, Vector2(220.0, 0.0), 2.0)
	assert_array(asked).contains_exactly(["mana_draught"])


func test_a_shield_goes_in_behind_it_and_strikes_from_behind_it() -> void:
	var delver: NetDelver = _delver(
		"res://src/resources/items/weapons/iron_sword.tres",
		"res://src/resources/items/shields/grave_shield.tres"
	)
	var fighter: ScriptedFighter = ScriptedFighter.new()
	fighter.begin(10.0)
	fighter.step(STEP, delver, delver.get_input(), Vector2(300.0, 0.0))
	assert_bool(delver.get_input().block).is_true()
	assert_float(delver.get_input().steer.x).is_greater(0.0)
	assert_bool(_run(fighter, delver, Vector2(60.0, 0.0), 1.0)).is_true()


func test_a_hurt_fighter_asks_for_a_healing_draught_once() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/bone_dagger.tres")
	var fighter: ScriptedFighter = ScriptedFighter.new()
	var asked: Array[String] = []
	fighter.drink_wanted.connect(func(kind: String) -> void: asked.append(kind))
	fighter.health_ratio = 0.2
	fighter.begin(5.0)
	_run(fighter, delver, Vector2(60.0, 0.0), 1.0)
	assert_array(asked).contains_exactly([""])


func test_with_nothing_in_sight_it_stands_and_holds_nothing() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/bone_dagger.tres")
	var fighter: ScriptedFighter = ScriptedFighter.new()
	fighter.begin(5.0)
	assert_bool(_run(fighter, delver, Vector2.INF, 0.5)).is_false()
	assert_vector(delver.get_input().steer).is_equal(Vector2.ZERO)


func test_a_scripted_player_awaits_until_released_and_fights_by_its_fighter() -> void:
	var delver: NetDelver = _delver("res://src/resources/items/weapons/bone_dagger.tres")
	var player: ScriptedPlayer = auto_free(ScriptedPlayer.new())
	add_child(player)
	var seen: Array[String] = []
	player.stepped.connect(func(step: String) -> void: seen.append(step))
	player.aim_at = func(_kind: String) -> Vector2: return delver.global_position + Vector2(50, 0)
	player.play(delver, PackedStringArray(["await:30", "spell:2", "fight:0.5", "quit"]))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(seen).contains_exactly(["await:30"])
	player.release()
	for frame in 40:
		await get_tree().process_frame
	assert_array(seen).contains(["spell:2", "fight:0.5"])
	assert_int(delver.get_input().spell).is_equal(2)
