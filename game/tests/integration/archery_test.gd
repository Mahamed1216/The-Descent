extends GdUnitTestSuite
## A delver with a bow, offline (decision 0070): a draw held costs stamina and slows, a release
## looses an arrow out of the bag the way the archer aims, a bow with no arrows looses nothing, an
## arrow stops at stone, a third fall whole to be gathered back, and a shot into the dark tells
## the archer nothing the dark hides.

const PLAYER_SCENE: String = "res://src/scenes/player/player.tscn"
const ENEMY_SCENE: String = "res://src/scenes/enemies/enemy.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const SKELETON: String = "res://src/resources/enemies/skeleton_warrior.tres"
const BOW: String = "res://src/resources/items/weapons/hunting_bow.tres"
const ARROWS: String = "res://src/resources/items/ammo/arrows.tres"

var _controller: VisibilityController
var _bus: NoiseBus
var _root: Node2D
var _told: Array[String] = []


func before_test() -> void:
	RunState.reset()
	RunState.start_run(1301)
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
	RunState.reset()


## A delver at [param at] facing east, a hunting bow in hand and [param arrows] in the bag.
func _archer(at: Vector2, arrows: int = 20) -> Player:
	var player: Player = auto_free(load(PLAYER_SCENE).instantiate())
	_root.add_child(player)
	player.global_position = at
	player.facing = Facing.Direction.EAST
	player.told.connect(func(text: String) -> void: _told.append(text))
	var equipment: Equipment = player.get_node("Equipment")
	var bow: ItemInstance = ItemInstance.new(load(BOW) as WeaponItem)
	bow.set_condition(1.0)
	equipment.get_loadout().equip(ItemSlot.Slot.WEAPON, bow)
	if arrows > 0:
		equipment.get_inventory().try_add(Quiver.fallen(load(ARROWS) as AmmoItem, arrows))
	_controller.set_viewer(player)
	return player


func _skeleton(at: Vector2) -> Enemy:
	var enemy: Enemy = auto_free(load(ENEMY_SCENE).instantiate())
	enemy.definition = load(SKELETON)
	_root.add_child(enemy)
	enemy.global_position = at
	enemy.set_facing(Vector2.LEFT)
	return enemy


func _torch(at: Vector2) -> void:
	var torch: Torch = auto_free(load(TORCH_SCENE).instantiate())
	_root.add_child(torch)
	torch.global_position = at
	torch.radius = 360.0


func _run_for(seconds: float) -> void:
	for frame in int(seconds * 60.0):
		await get_tree().physics_frame


func _arrows_flying() -> Array[Node]:
	return _root.find_children("*", "Bolt", false, false)


func _arrows_left(player: Player) -> int:
	var equipment: Equipment = player.get_node("Equipment")
	return Quiver.arrows_in(equipment.get_inventory().get_grid(), &"arrow")


func _press(player: Player, pressed: bool) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = &"attack"
	event.pressed = pressed
	player._unhandled_input(event)


## Draws for [param held] seconds of the archer's clock, then lets go.
func _loose(player: Player, held: float) -> void:
	_press(player, true)
	player._charge_started_at -= held
	_press(player, false)


func test_the_bow_is_in_hand() -> void:
	var player: Player = _archer(Vector2.ZERO)
	await get_tree().process_frame
	assert_str(String(player.weapon.id)).is_equal("hunting_bow")
	assert_object(player.archery).is_not_null()


func test_holding_a_draw_costs_stamina() -> void:
	var player: Player = _archer(Vector2.ZERO)
	await get_tree().process_frame
	var before: float = player.get_stamina().get_current()
	_press(player, true)
	await _run_for(0.5)
	assert_float(player.get_stamina().get_current()).is_less(before - 3.0)
	assert_bool(player._is_drawing()).is_true()


func test_a_full_draw_looses_an_arrow_out_of_the_bag_at_what_it_aims_at() -> void:
	var player: Player = _archer(Vector2.ZERO)
	var skeleton: Enemy = _skeleton(Vector2(320.0, 0.0))
	_torch(Vector2(160.0, 0.0))
	await get_tree().process_frame
	var health: HealthPool = skeleton.get_combatant().get_health()
	var before: float = health.get_current()
	_loose(player, 0.9)
	await _run_for(0.1)
	assert_int(_arrows_left(player)).is_equal(19)
	await _run_for(0.6)
	assert_float(health.get_current()).is_less(before)
	assert_array(_arrows_flying()).is_empty()


func test_a_snap_shot_does_not_reach_as_far_as_a_full_draw() -> void:
	var player: Player = _archer(Vector2.ZERO)
	var skeleton: Enemy = _skeleton(Vector2(500.0, 0.0))
	await get_tree().process_frame
	var health: HealthPool = skeleton.get_combatant().get_health()
	var before: float = health.get_current()
	_loose(player, 0.1)
	await _run_for(1.0)
	# Loosed and spent, and fallen short.
	assert_int(_arrows_left(player)).is_equal(19)
	assert_float(health.get_current()).is_equal(before)


func test_a_bow_with_no_arrows_looses_nothing_and_costs_nothing() -> void:
	var player: Player = _archer(Vector2.ZERO, 0)
	await get_tree().process_frame
	var before: float = player.get_stamina().get_current()
	_loose(player, 0.9)
	await _run_for(0.2)
	assert_array(_arrows_flying()).is_empty()
	assert_array(_told).contains(["You have no arrows."])
	assert_float(player.get_stamina().get_current()).is_equal_approx(before, 0.01)


func test_an_arrow_stops_at_a_wall() -> void:
	WallGeometry.build(_root, [Rect2(140.0, -200.0, 32.0, 400.0)], _controller)
	var player: Player = _archer(Vector2.ZERO)
	var skeleton: Enemy = _skeleton(Vector2(320.0, 0.0))
	await get_tree().process_frame
	var health: HealthPool = skeleton.get_combatant().get_health()
	var before: float = health.get_current()
	_loose(player, 0.9)
	await _run_for(0.8)
	assert_float(health.get_current()).is_equal(before)
	assert_array(_arrows_flying()).is_empty()


func test_an_arrow_that_falls_whole_is_laid_and_gathered_back_into_the_bundle() -> void:
	WallGeometry.build(_root, [Rect2(240.0, -200.0, 32.0, 400.0)], _controller)
	var player: Player = _archer(Vector2.ZERO)
	await get_tree().process_frame
	# Every arrow falls whole, for the test.
	player.archery.rng = DeterministicRng.new(1)
	var always: AmmoItem = (load(ARROWS) as AmmoItem).duplicate()
	always.recover_share = 1.0
	var equipment: Equipment = player.get_node("Equipment")
	var carried: ItemInstance = Quiver.bundles_in(equipment.get_inventory().get_grid(), &"arrow")[0]
	carried.definition = always
	var fell: Array = []
	player.archery.arrow_fell.connect(
		func(bundle: ItemInstance, at: Vector2) -> void: fell.append([bundle, at])
	)
	_loose(player, 0.9)
	await _run_for(0.6)
	assert_int(fell.size()).is_equal(1)
	var bundle: ItemInstance = fell[0][0]
	assert_int(bundle.charges_remaining).is_equal(1)
	# It lies on this side of the wall it struck.
	assert_float((fell[0][1] as Vector2).x).is_less(240.0)
	bundle.definition = always
	assert_bool(equipment.try_pick_up(bundle)).is_true()
	assert_int(carried.charges_remaining).is_equal(20)
	assert_int(Quiver.bundles_in(equipment.get_inventory().get_grid(), &"arrow").size()).is_equal(1)


func test_a_shot_into_the_dark_strikes_what_is_there_and_tells_the_archer_nothing() -> void:
	var player: Player = _archer(Vector2.ZERO)
	var skeleton: Enemy = _skeleton(Vector2(300.0, 0.0))
	await get_tree().process_frame
	await get_tree().process_frame
	# The skeleton stands in the dark: not drawn, so nothing about it is on screen.
	assert_bool(skeleton.visible).is_false()
	var health: HealthPool = skeleton.get_combatant().get_health()
	var before: float = health.get_current()
	var landed: Array = []
	player.attack_landed.connect(
		func(target: Node, outcome: DefenceOutcome) -> void: landed.append([target, outcome])
	)
	_loose(player, 0.9)
	await get_tree().process_frame
	await get_tree().process_frame
	# The arrow is hidden where the dark hides, as a creature is.
	for arrow: Node in _arrows_flying():
		assert_bool((arrow as Node2D).visible).is_false()
	await _run_for(0.6)
	# Struck all the same: a shot into the dark hits what is there.
	assert_float(health.get_current()).is_less(before)
	# And the archer learns nothing of it: no hit reported, no word, and the skeleton unseen.
	assert_array(landed).is_empty()
	assert_array(_told).is_empty()
	assert_bool(skeleton.visible).is_false()


func test_the_hud_counts_the_arrows_while_a_bow_is_in_hand() -> void:
	var built: Node2D = auto_free(load("res://src/scenes/dungeon/dungeon_floor.tscn").instantiate())
	add_child(built)
	await get_tree().process_frame
	var hud: RunHud = built.get_node("%RunHud")
	var player: Player = built.get("_player")
	var equipment: Equipment = player.get_node("Equipment")
	await get_tree().process_frame
	# A blade in hand: no count shown.
	assert_int(hud.arrows).is_equal(-1)
	var bow: ItemInstance = ItemInstance.new(load(BOW) as WeaponItem)
	equipment.get_loadout().equip(ItemSlot.Slot.WEAPON, bow)
	equipment.get_inventory().try_add(Quiver.fallen(load(ARROWS) as AmmoItem, 20))
	equipment.get_inventory().try_add(Quiver.fallen(load(ARROWS) as AmmoItem, 7))
	await get_tree().process_frame
	assert_int(hud.arrows).is_equal(27)
	Quiver.spend(equipment.get_inventory().get_grid(), &"arrow")
	await get_tree().process_frame
	assert_int(hud.arrows).is_equal(26)
