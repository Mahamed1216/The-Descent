extends GdUnitTestSuite
## HOW TO PLAY (decision 0060): opened from the menu, the keys as the player has bound them, pages
## that fit the plate, and the hints turned off or told again.

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"


func before_test() -> void:
	SceneRouter.enabled = false


func after_test() -> void:
	SceneRouter.enabled = true
	Settings.change(GameSettings.new())
	Settings.reset_bindings()


func _menu() -> MainMenu:
	var menu: MainMenu = auto_free(load(MENU_SCENE).instantiate())
	add_child(menu)
	return menu


func _press(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _key(code: Key) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	return key


func _value_of(lines: Array[Array], name: String) -> String:
	for line in lines:
		if str(line[0]) == name:
			return str(line[1])
	return "(no such line)"


func test_the_menu_opens_how_to_play_and_escape_shuts_it() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	assert_int(MainMenu.HINTS.size()).is_equal(MainMenu.ENTRIES.size())
	assert_str(MainMenu.ENTRIES[MainMenu.Entry.HOW_TO_PLAY]).is_equal("HOW TO PLAY")
	menu.choose(MainMenu.Entry.HOW_TO_PLAY)
	var panel: HowToPlayPanel = menu.get_node("%HowToPlay")
	assert_bool(panel.visible).is_true()
	assert_bool(menu.is_panel_open()).is_true()
	panel.handle(_press(&"ui_cancel"))
	assert_bool(panel.visible).is_false()
	assert_bool(menu.is_panel_open()).is_false()


func test_the_last_entry_clears_the_line_under_the_list() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	var last: Rect2 = menu.entry_rect(MainMenu.ENTRIES.size() - 1)
	assert_float(last.end.y).is_less(menu.size.y - 48.0)


func test_the_keys_are_shown_as_bound_and_a_rebound_key_at_once() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.HOW_TO_PLAY)
	var panel: HowToPlayPanel = menu.get_node("%HowToPlay")
	assert_int(panel.get_page()).is_equal(HowToPlayPanel.Page.KEYS)
	var torch: String = GameSettings.ACTION_NAMES[&"torch_toggle"]
	assert_str(_value_of(panel.lines(), torch)).is_equal(RunHud.input_label(&"torch_toggle"))
	assert_str(_value_of(panel.lines(), "Attack")).is_equal("Left mouse")
	assert_str(_value_of(panel.lines(), "Move")).is_equal("W A S D")

	Settings.rebind(&"torch_toggle", _key(KEY_K))
	assert_str(_value_of(panel.lines(), torch)).is_equal("K")
	Settings.rebind(&"attack", _key(KEY_J))
	assert_str(_value_of(panel.lines(), "Attack")).is_equal("J")


func test_the_pages_turn_round_and_every_written_line_fits_the_plate() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.HOW_TO_PLAY)
	var panel: HowToPlayPanel = menu.get_node("%HowToPlay")
	panel.handle(_press(&"ui_left"))
	assert_int(panel.get_page()).is_equal(HowToPlayPanel.Page.HINTS)
	panel.handle(_press(&"ui_right"))
	assert_int(panel.get_page()).is_equal(HowToPlayPanel.Page.KEYS)
	var room: float = HowToPlayPanel.PLATE.size.x - 24.0
	for page: int in [HowToPlayPanel.Page.DARK, HowToPlayPanel.Page.RUN, HowToPlayPanel.Page.CAMP]:
		panel.show_page(page)
		assert_int(panel.lines().size()).is_greater(4)
		for line in panel.lines():
			assert_float(float(PixelText.width_of(str(line[0])))).is_less_equal(room)
	# The keys page is longer than the plate, and scrolls.
	panel.show_page(HowToPlayPanel.Page.KEYS)
	assert_int(panel.lines().size()).is_greater(panel.capacity())
	for step in panel.lines().size():
		panel.handle(_press(&"ui_down"))
	assert_bool(panel.line_rect(panel.lines().size() - 1).has_area()).is_true()
	assert_bool(panel.line_rect(0).has_area()).is_false()


func test_hints_can_be_turned_off_and_told_again() -> void:
	Settings.note_hint(HintBook.TORCH)
	Settings.note_hint(HintBook.DOORS)
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.HOW_TO_PLAY)
	var panel: HowToPlayPanel = menu.get_node("%HowToPlay")
	panel.show_page(HowToPlayPanel.Page.HINTS)
	assert_str(_value_of(panel.lines(), "Hints on the floor")).is_equal("On")
	assert_str(_value_of(panel.lines(), "Tell every hint again")).is_equal(
		"2 of %d told" % HintBook.ALL.size()
	)
	panel.handle(_press(&"ui_accept"))
	assert_bool(Settings.data.hints_enabled).is_false()
	assert_str(_value_of(panel.lines(), "Hints on the floor")).is_equal("Off")

	panel.handle(_press(&"ui_down"))
	panel.handle(_press(&"ui_accept"))
	assert_array(Settings.data.hints_seen).is_empty()
	# Still off: telling them again does not turn them on.
	assert_bool(Settings.data.hints_enabled).is_false()

	panel.handle(_press(&"ui_down"))
	panel.handle(_press(&"ui_accept"))
	assert_bool(panel.visible).is_false()
