extends GdUnitTestSuite
## The menu Escape opens during a run: over the floor and never over the pack or the map,
## never stopping the dungeon, and an abandoned run settled exactly as a death.

const FLOOR_SCENE: String = "res://src/scenes/dungeon/dungeon_floor.tscn"
const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"

var _floor: Node2D


func before_test() -> void:
	SceneRouter.enabled = false
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	RunState.start_run(2024)


func after_test() -> void:
	SceneRouter.enabled = true
	RunState.reset()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()


func _enter_floor() -> Player:
	_floor = auto_free(load(FLOOR_SCENE).instantiate())
	add_child(_floor)
	await get_tree().process_frame
	await get_tree().process_frame
	return _floor.get_node("%Player")


func _menu() -> RunMenu:
	return _floor.get_node("RunMenuLayer/RunMenu")


## Presses [param code] and lets it go, through the whole of input in the order the game
## hands it round: whatever is open first, the floor last.
func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		get_viewport().push_input(key)


func test_escape_opens_the_menu_and_the_dungeon_does_not_stop() -> void:
	var player: Player = await _enter_floor()
	_press(KEY_ESCAPE)
	assert_bool(_menu().is_open()).is_true()
	assert_bool(player.input_enabled).is_false()
	# PvPvE: a floor shared with other parties cannot stop for one player's menu.
	assert_bool(get_tree().paused).is_false()
	assert_bool(player.can_process()).is_true()

	_press(KEY_ESCAPE)
	assert_bool(_menu().is_open()).is_false()
	assert_bool(player.input_enabled).is_true()


func test_escape_shuts_the_pack_or_the_map_before_it_opens_the_menu() -> void:
	await _enter_floor()
	var pack: InventoryScreen = _floor.get_node("%InventoryScreen")
	pack.set_open(true)
	_press(KEY_ESCAPE)
	assert_bool(pack.is_open()).is_false()
	assert_bool(_menu().is_open()).is_false()

	var map: MapScreen = _floor.get_node("%Map")
	map.set_open(true)
	_press(KEY_ESCAPE)
	assert_bool(map.is_open()).is_false()
	assert_bool(_menu().is_open()).is_false()


func test_nothing_behind_the_menu_takes_a_key_while_it_is_open() -> void:
	await _enter_floor()
	var pack: InventoryScreen = _floor.get_node("%InventoryScreen")
	_press(KEY_ESCAPE)
	_press(KEY_TAB)
	assert_bool(pack.is_open()).is_false()
	assert_bool(_menu().is_open()).is_true()


func test_the_settings_open_from_the_menu_and_close_back_to_it() -> void:
	await _enter_floor()
	var menu: RunMenu = _menu()
	menu.open()
	menu.choose(RunMenu.Entry.SETTINGS)
	assert_bool(menu.is_settings_open()).is_true()
	_press(KEY_ESCAPE)
	assert_bool(menu.is_settings_open()).is_false()
	assert_bool(menu.is_open()).is_true()


func test_abandoning_asks_first_and_enter_keeps_going() -> void:
	await _enter_floor()
	var menu: RunMenu = _menu()
	menu.open()
	menu.choose(RunMenu.Entry.ABANDON)
	assert_bool(menu.is_confirming()).is_true()
	# The safe answer is the one already chosen.
	assert_int(menu.get_answer()).is_equal(0)
	_press(KEY_ENTER)
	assert_bool(menu.is_confirming()).is_false()
	assert_int(RunState.phase).is_equal(RunState.Phase.IN_RUN)


func test_an_abandoned_run_is_settled_as_a_death() -> void:
	# Only full extraction lets loot leave the floor.
	await _enter_floor()
	var carried: CarriedLoadout = RunState.carried
	carried.bag.place_auto(ItemInstance.new(load(SKULL)))
	carried.safe_box.place_auto(ItemInstance.new(load(SKULL)))
	carried.gold = 40
	var stash_before: int = Profile.data.stash.get_count()
	var gold_before: int = Profile.data.gold

	var menu: RunMenu = _menu()
	menu.open()
	menu.choose(RunMenu.Entry.ABANDON)
	menu.answer(true)

	assert_int(RunState.phase).is_equal(RunState.Phase.ENDED)
	assert_bool(RunState.extracted).is_false()
	# The safe box came home and nothing else: not the bag, not what was worn, not the gold.
	assert_int(Profile.data.stash.get_count()).is_equal(stash_before + 1)
	assert_int(Profile.data.gold).is_equal(gold_before)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.HUB)


func test_every_word_on_the_menu_fits_on_its_plate() -> void:
	await _enter_floor()
	var menu: RunMenu = _menu()
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(960.0, 540.0))
	assert_bool(screen.encloses(RunMenu.PLATE)).is_true()
	assert_int(PixelText.width_of("Enter to choose, Esc to go back")).is_less_equal(
		int(RunMenu.PLATE.size.x) - 24
	)
	menu.open()
	for index in RunMenu.ENTRIES.size():
		assert_bool(RunMenu.PLATE.encloses(menu.row_rect(index))).is_true()
	menu.choose(RunMenu.Entry.ABANDON)
	for line in menu.warning_lines():
		assert_int(PixelText.width_of(line)).is_less_equal(int(RunMenu.PLATE.size.x) - 40)
	for index in RunMenu.ANSWERS.size():
		var row: Rect2 = menu.row_rect(index)
		assert_bool(RunMenu.PLATE.encloses(row)).is_true()
		assert_float(row.end.y).is_less(RunMenu.PLATE.end.y - 30.0)


func test_the_menu_does_not_open_once_the_run_is_over() -> void:
	await _enter_floor()
	RunState.end_run(false)
	_press(KEY_ESCAPE)
	assert_bool(_menu().is_open()).is_false()


func test_dying_in_the_menu_shuts_it_and_gives_the_dead_no_controls() -> void:
	var player: Player = await _enter_floor()
	var menu: RunMenu = _menu()
	menu.open()
	var health: HealthPool = player.get_combatant().get_health()
	health.apply(DamagePacket.new(health.get_capacity() * 10.0, DamageType.Kind.BLUNT, 0.0))
	assert_bool(menu.is_open()).is_false()
	assert_bool(player.input_enabled).is_false()
	# The floor waits a moment on a death before it leaves; let it, rather than free the
	# floor under it.
	await get_tree().create_timer(1.7).timeout
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.HUB)
