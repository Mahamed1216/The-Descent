extends GdUnitTestSuite
## A delver with a focus, offline (decision 0071): a tap casts the spell chosen and pays for it,
## a hold swings the staff, a cast slows and a stagger breaks it for half its mana; Ward turns a
## blow, Frost Nova slows what is near and in sight, and Wisp Light lights as a torch does and no
## further; meditating brings mana back until a blow breaks it; and a mana draught restores half.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const SKELETON: String = "res://src/resources/enemies/skeleton_warrior.tres"
const ASH_STAFF: String = "res://src/resources/items/weapons/ash_staff.tres"
const RIME_STAFF: String = "res://src/resources/items/weapons/rime_staff.tres"
const MANA_DRAUGHT: String = "res://src/resources/items/consumables/mana_draught.tres"

var _controller: VisibilityController
var _bus: NoiseBus
var _root: Node2D
var _told: Array[String] = []


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1302)
	_told.clear()
	_controller = auto_free(VisibilityController.new())
	var profile: VisionProfile = VisionProfile.new()
	profile.dark_vision_radius = 0.0
	profile.personal_glow_radius = 0.0
	_controller.vision_profile = profile
	_controller.track_explored = false
	add_child(_controller)
	_bus = auto_free(NoiseBus.new())
	add_child(_bus)
	_root = auto_free(Node2D.new())
	add_child(_root)


func after_test() -> void:
	Input.action_release("meditate")
	RunState.reset()


## A delver at [param at] facing east with [param focus] in hand and [param mana] to spend.
func _caster(at: Vector2, focus: String = ASH_STAFF, mana: float = 100.0) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.facing = Facing.Direction.EAST
	player.told.connect(func(text: String) -> void: _told.append(text))
	var staff: ItemInstance = ItemInstance.new(load(focus) as WeaponItem)
	staff.set_condition(1.0)
	player.get_node("Equipment").get_loadout().equip(ItemSlot.Slot.WEAPON, staff)
	player.spellcasting.mana.set_capacity(mana)
	_controller.set_viewer(player)
	return player


func _skeleton(at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(SKELETON)
	_root.add_child(enemy)
	enemy.global_position = at
	enemy.set_facing(Vector2.LEFT)
	return enemy


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


func _press(player: Player, pressed: bool) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"attack"
	event.pressed = pressed
	player._unhandled_input(event)


func _tap(player: Player) -> void:
	_press(player, true)
	_press(player, false)


## Chooses the spell called [param id] on the focus in hand.
func _choose(player: Player, id: StringName) -> void:
	for step in 4:
		if player.spellcasting.chosen_spell().id == id:
			return
		player.spellcasting.choose(1)


func test_a_tap_casts_spark_paying_its_mana_and_its_bolt_strikes() -> void:
	var player: Player = _caster(Vector2.ZERO)
	var skeleton: Enemy = _skeleton(Vector2(240.0, 0.0))
	await get_tree().process_frame
	var health: HealthPool = skeleton.get_combatant().get_health()
	var before: float = health.get_current()
	_tap(player)
	assert_bool(player.spellcasting.is_casting()).is_true()
	assert_float(player.spellcasting.mana.get_current()).is_equal(92.0)
	# Casting slows the caster and turns them to their aim, as a bow's draw does.
	assert_bool(player._is_drawing()).is_true()
	await _run_for(0.8)
	assert_bool(player.spellcasting.is_casting()).is_false()
	assert_float(health.get_current()).is_less(before)


func test_a_hold_swings_the_staff_for_no_mana() -> void:
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	_press(player, true)
	player._charge_started_at -= 0.6
	_press(player, false)
	assert_bool(player.spellcasting.is_casting()).is_false()
	assert_bool(player.is_attacking()).is_true()
	assert_float(player.spellcasting.mana.get_current()).is_equal(100.0)


func test_without_the_mana_nothing_is_cast_and_the_caster_is_told() -> void:
	var player: Player = _caster(Vector2.ZERO, ASH_STAFF, 5.0)
	await get_tree().process_frame
	_tap(player)
	assert_bool(player.spellcasting.is_casting()).is_false()
	assert_array(_told).contains(["Not enough mana."])
	assert_float(player.spellcasting.mana.get_current()).is_equal(5.0)


func test_a_stagger_breaks_a_cast_and_half_its_mana_is_lost() -> void:
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	_choose(player, &"wisp_light")
	_tap(player)
	assert_float(player.spellcasting.mana.get_current()).is_equal(88.0)
	player.get_combatant().get_stagger().force_stagger()
	await get_tree().process_frame
	assert_bool(player.spellcasting.is_casting()).is_false()
	assert_float(player.spellcasting.mana.get_current()).is_equal(94.0)
	assert_array(_told).contains(["Your spell is broken."])
	await _run_for(0.8)
	assert_array(_root.find_children("*", "Wisp", false, false)).is_empty()


func test_ward_turns_the_next_blow_up_to_thirty() -> void:
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	_choose(player, &"ward")
	_tap(player)
	await _run_for(0.6)
	assert_bool(player.get_combatant().barrier.is_up()).is_true()
	var health: HealthPool = player.get_combatant().get_health()
	var before: float = health.get_current()
	player.receive_attack(DamagePacket.new(25.0, DamageType.Kind.SLASH, 0.0))
	assert_float(health.get_current()).is_equal(before)
	player.receive_attack(DamagePacket.new(25.0, DamageType.Kind.SLASH, 0.0))
	assert_float(health.get_current()).is_less(before)


func test_frost_nova_slows_what_is_near_and_in_sight_and_waits_to_be_cast_again() -> void:
	WallGeometry.build(_root, [Rect2(-120.0, -200.0, 32.0, 400.0)], _controller)
	var player: Player = _caster(Vector2.ZERO, RIME_STAFF)
	var near: Enemy = _skeleton(Vector2(80.0, 0.0))
	var behind_stone: Enemy = _skeleton(Vector2(-160.0, 0.0))
	var far: Enemy = _skeleton(Vector2(300.0, 0.0))
	await get_tree().process_frame
	_choose(player, &"frost_nova")
	_tap(player)
	await _run_for(1.1)
	assert_bool(near.snare.is_held()).is_true()
	assert_bool(behind_stone.snare.is_held()).is_false()
	assert_bool(far.snare.is_held()).is_false()
	assert_float(player.spellcasting.mana.get_current()).is_equal(60.0)
	_tap(player)
	assert_bool(player.spellcasting.is_casting()).is_false()
	assert_array(_told).contains(["Frost Nova is not ready."])


func test_wisp_light_lights_as_a_torch_does_and_no_further() -> void:
	var player: Player = _caster(Vector2.ZERO)
	var lit: Enemy = _skeleton(Vector2(300.0, 0.0))
	var beyond: Enemy = _skeleton(Vector2(560.0, 0.0))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(lit.visible).is_false()
	_choose(player, &"wisp_light")
	_tap(player)
	await _run_for(0.7)
	var wisps: Array[Node] = _root.find_children("*", "Wisp", false, false)
	assert_int(wisps.size()).is_equal(1)
	var wisp: Wisp = wisps[0] as Wisp
	# Thrown its reach ahead, the way the caster faces.
	assert_float(wisp.global_position.x).is_equal_approx(240.0, 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	# Within its light, seen; beyond it, the dark still hides.
	assert_bool(lit.visible).is_true()
	assert_bool(beyond.visible).is_false()


func test_a_wisp_stops_short_of_stone() -> void:
	WallGeometry.build(_root, [Rect2(120.0, -200.0, 32.0, 400.0)], _controller)
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	_choose(player, &"wisp_light")
	_tap(player)
	await _run_for(0.7)
	var wisp: Wisp = _root.find_children("*", "Wisp", false, false)[0] as Wisp
	assert_float(wisp.global_position.x).is_less(120.0)


func test_meditating_brings_mana_back_fast_until_a_blow_breaks_it() -> void:
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	player.spellcasting.mana.try_spend(60.0)
	Input.action_press("meditate")
	await _run_for(1.0)
	assert_bool(player.spellcasting.meditating).is_true()
	assert_float(player.spellcasting.mana.get_current()).is_greater(46.0)
	player.receive_attack(DamagePacket.new(1.0, DamageType.Kind.SLASH, 0.0))
	assert_bool(player.spellcasting.meditating).is_false()
	# Broken, it stays broken while the key is held...
	await _run_for(0.3)
	assert_bool(player.spellcasting.meditating).is_false()
	# ...and is taken up again with the key pressed anew.
	Input.action_release("meditate")
	await _run_for(0.1)
	Input.action_press("meditate")
	await _run_for(0.2)
	assert_bool(player.spellcasting.meditating).is_true()
	Input.action_release("meditate")


func test_nobody_meditates_with_a_light_burning_in_hand() -> void:
	var player: Player = _caster(Vector2.ZERO)
	var torch: Torch = auto_free(load("res://src/scenes/vision/torch.tscn").instantiate())
	_root.add_child(torch)
	player.attach_torch(torch)
	torch.lit = true
	await get_tree().process_frame
	Input.action_press("meditate")
	await _run_for(0.3)
	assert_bool(player.spellcasting.meditating).is_false()
	Input.action_release("meditate")


func test_a_mana_draught_restores_half_the_pool() -> void:
	var player: Player = _caster(Vector2.ZERO)
	await get_tree().process_frame
	player.spellcasting.mana.try_spend(80.0)
	var draught: ItemInstance = ItemInstance.new(load(MANA_DRAUGHT) as ManaDraughtItem)
	player.get_node("Equipment").get_inventory().try_add(draught)
	assert_bool(player.get_supplies().use(draught)).is_true()
	assert_float(player.spellcasting.mana.get_current()).is_equal(70.0)
	# At full mana, kept rather than wasted.
	var second: ItemInstance = ItemInstance.new(load(MANA_DRAUGHT) as ManaDraughtItem)
	player.get_node("Equipment").get_inventory().try_add(second)
	player.spellcasting.mana.restore(100.0)
	assert_bool(player.get_supplies().use(second)).is_false()
	assert_array(_told).contains(["Your mana is full."])
