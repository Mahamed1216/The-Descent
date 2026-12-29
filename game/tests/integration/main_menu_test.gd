extends GdUnitTestSuite
## The main menu and what hangs off it: where each entry goes, the settings and the keys,
## the party, and getting back to the menu from the camp without losing anything packed.

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"
const HUB_SCENE: String = "res://src/scenes/ui/hub_screen.tscn"
const SKULL: String = "res://src/resources/items/trophies/rattler_skull.tres"


func before_test() -> void:
	SceneRouter.enabled = false


func after_test() -> void:
	SceneRouter.enabled = true
	# Put every key back and every setting to its default, so nothing leaks into the next
	# suite: a test that rebinds movement would break every test that walks.
	Settings.change(GameSettings.new())
	Settings.reset_bindings()
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()


func _menu() -> MainMenu:
	var menu: MainMenu = auto_free(load(MENU_SCENE).instantiate())
	add_child(menu)
	return menu


func _key(code: Key) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = code
	key.keycode = code
	key.pressed = true
	return key


func test_the_game_starts_on_the_menu() -> void:
	assert_str(str(ProjectSettings.get_setting("application/run/main_scene"))).is_equal(
		SceneRouter.MAIN_MENU
	)


func test_play_and_the_stash_lead_to_the_camp() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.PLAY)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.HUB)
	SceneRouter.last_requested_path = ""
	menu.choose(MainMenu.Entry.STASH)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.HUB)


func test_the_crucible_and_the_night_market_are_sections_of_their_own() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.CRUCIBLE)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.CRUCIBLE)
	menu.choose(MainMenu.Entry.MARKET)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MARKET)
	assert_int(MainMenu.HINTS.size()).is_equal(MainMenu.ENTRIES.size())


func test_the_keys_move_down_the_list_and_round() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	for step in MainMenu.ENTRIES.size():
		menu._unhandled_input(_key(KEY_DOWN))
	assert_int(menu.get_selected()).is_equal(0)
	menu._unhandled_input(_key(KEY_UP))
	assert_int(menu.get_selected()).is_equal(MainMenu.ENTRIES.size() - 1)


func test_the_settings_open_over_the_menu_and_close_again() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = menu.get_node("%Settings")
	assert_bool(settings.visible).is_true()
	assert_bool(menu.is_panel_open()).is_true()
	menu._unhandled_input(_key(KEY_ESCAPE))
	assert_bool(settings.visible).is_false()


func test_a_key_is_rebound_by_choosing_it_and_pressing_the_new_one() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = menu.get_node("%Settings")
	# Over to the controls, the last tab, down to the first action, and choose it.
	settings.handle(_key(KEY_LEFT))
	assert_int(settings.get_tab()).is_equal(SettingsPanel.Tab.CONTROLS)
	settings.handle(_key(KEY_DOWN))
	settings.handle(_key(KEY_ENTER))
	assert_bool(settings.is_listening()).is_true()
	settings.handle(_key(KEY_T))
	assert_bool(settings.is_listening()).is_false()
	var first: StringName = GameSettings.BINDABLE[0]
	var events: Array[InputEvent] = InputMap.action_get_events(first)
	assert_int(events.size()).is_equal(1)
	assert_int((events[0] as InputEventKey).physical_keycode).is_equal(KEY_T)
	# Saved, so it is still bound after a restart.
	assert_array(Settings.read().bindings[first]).is_equal([{"key": KEY_T}])

	Settings.reset_bindings()
	assert_int(InputMap.action_get_events(first).size()).is_equal(
		Settings.default_events(first).size()
	)


func test_escape_gives_up_on_a_rebinding() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = menu.get_node("%Settings")
	settings.handle(_key(KEY_LEFT))
	settings.handle(_key(KEY_DOWN))
	settings.handle(_key(KEY_ENTER))
	assert_bool(settings.is_listening()).is_true()
	var before: int = InputMap.action_get_events(GameSettings.BINDABLE[0]).size()
	settings.handle(_key(KEY_ESCAPE))
	assert_bool(settings.is_listening()).is_false()
	assert_int(InputMap.action_get_events(GameSettings.BINDABLE[0]).size()).is_equal(before)


func test_a_setting_changed_is_applied_and_kept() -> void:
	var changed: GameSettings = GameSettings.new()
	changed.view_3d = false
	changed.quality = GameSettings.Quality.LOW
	Settings.change(changed)
	assert_bool(bool(ProjectSettings.get_setting(WorldView.SETTING, true))).is_false()
	assert_int(WorldView.quality).is_equal(GameSettings.Quality.LOW)
	assert_bool(Settings.read().view_3d).is_false()


func test_the_party_says_why_nobody_can_be_invited_yet() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	menu.choose(MainMenu.Entry.PARTY)
	var party: PartyPanel = menu.get_node("%Party")
	assert_bool(party.visible).is_true()
	assert_bool(party.can_invite()).is_false()
	assert_array(party.members()).has_size(PartyPanel.SIZE)
	assert_str(party.members()[0]).is_equal("You")
	menu._unhandled_input(_key(KEY_ESCAPE))
	assert_bool(party.visible).is_false()


func test_every_word_on_the_panels_fits_inside_them() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(960.0, 540.0))
	menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = menu.get_node("%Settings")
	assert_bool(screen.encloses(SettingsPanel.PLATE)).is_true()
	for hint in [SettingsPanel.HINT, SettingsPanel.HINT_LISTENING]:
		assert_int(PixelText.width_of(hint)).is_less_equal(int(SettingsPanel.PLATE.size.x) - 32)
	for tab in SettingsPanel.TABS.size():
		_assert_rows_fit(settings)
		settings.handle(_key(KEY_RIGHT))
	# Every key waiting to be rebound, the longest names among them.
	assert_int(settings.get_tab()).is_equal(SettingsPanel.Tab.VIDEO)
	settings.handle(_key(KEY_LEFT))
	for index in GameSettings.BINDABLE.size():
		settings.handle(_key(KEY_DOWN))
		# More keys than the plate holds: the list scrolls to keep the chosen one in view.
		assert_bool(settings.is_row_shown(index)).is_true()
		settings.handle(_key(KEY_ENTER))
		assert_bool(settings.is_listening()).is_true()
		_assert_rows_fit(settings)
		settings.handle(_key(KEY_ESCAPE))
	settings.close()

	menu.choose(MainMenu.Entry.PARTY)
	var party: PartyPanel = menu.get_node("%Party")
	assert_bool(screen.encloses(PartyPanel.PLATE)).is_true()
	assert_bool(PartyPanel.PLATE.encloses(party.note_rect())).is_true()
	assert_float(party.note_rect().end.y).is_less_equal(party.back_rect().position.y)
	for line in party.note_lines():
		assert_int(PixelText.width_of(line)).is_less_equal(int(party.note_rect().size.x))
	# The way in, its words, and a line of what came of it, all above the way back.
	assert_bool(PartyPanel.PLATE.encloses(party.enter_rect())).is_true()
	assert_int(PixelText.width_of(PartyPanel.ENTER)).is_less_equal(
		int(party.enter_rect().size.x) - 20
	)
	assert_float(party.enter_rect().end.y + 8.0 + float(GlyphPainter.LINE_HEIGHT)).is_less_equal(
		party.back_rect().position.y
	)


## Every row of the tab showing has room for its name and its value side by side, and the
## last ends above the hint.
func _assert_rows_fit(settings: SettingsPanel) -> void:
	var shown: Array[Array] = settings.rows()
	for index in shown.size():
		if not settings.is_row_shown(index):
			continue
		var box: Rect2 = settings.row_rect(index)
		var words: int = (
			PixelText.width_of(str(shown[index][0])) + PixelText.width_of(str(shown[index][1]))
		)
		assert_int(words + 24).override_failure_message(str(shown[index])).is_less_equal(
			int(box.size.x) - 12
		)
		assert_float(box.end.y).is_less_equal(settings.rows_limit())


func test_leaving_the_camp_puts_what_was_packed_back_in_the_stash() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	var hub: HubScreen = auto_free(load(HUB_SCENE).instantiate())
	add_child(hub)
	await get_tree().process_frame
	var skull: ItemInstance = ItemInstance.new(load(SKULL))
	var entry: CarriedLoadout = hub.get("_entry")
	entry.bag.place_auto(skull)
	var before: int = Profile.data.stash.get_count()

	assert_bool(hub.leave_to_menu()).is_true()
	assert_int(entry.bag.get_count()).is_equal(0)
	assert_int(Profile.data.stash.get_count()).is_equal(before + 1)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAIN_MENU)


func test_a_full_stash_keeps_the_player_in_the_camp() -> void:
	SaveService.delete_slot(Profile.SLOT)
	Profile.reset()
	RunState.reset()
	var hub: HubScreen = auto_free(load(HUB_SCENE).instantiate())
	add_child(hub)
	await get_tree().process_frame
	while Profile.data.stash.place_auto(ItemInstance.new(load(SKULL))) != InventoryGrid.NONE:
		pass
	var entry: CarriedLoadout = hub.get("_entry")
	entry.bag.place_auto(ItemInstance.new(load(SKULL)))
	SceneRouter.last_requested_path = ""

	assert_bool(hub.leave_to_menu()).is_false()
	assert_int(entry.bag.get_count()).is_equal(1)
	assert_str(SceneRouter.last_requested_path).is_not_equal(SceneRouter.MAIN_MENU)


func test_online_the_party_offers_the_way_in_once_and_says_what_came_of_it() -> void:
	GameApi.enabled = true
	GameApi.set_session("test", "3f2a9c1e-0000-4000-8000-000000000000")
	var party: PartyPanel = auto_free(PartyPanel.new())
	add_child(party)
	party.open()
	var asked: Array[int] = [0]
	party.enter_requested.connect(func() -> void: asked[0] += 1)
	assert_bool(party.can_enter()).is_true()
	party.handle(_key(KEY_ENTER))
	party.handle(_key(KEY_ENTER))
	# Asked once, however often the key is pressed while the answer is awaited.
	assert_int(asked[0]).is_equal(1)
	assert_bool(party.can_enter()).is_false()
	assert_str(party.words).is_not_empty()
	party.say("The way in is closed for now.")
	assert_bool(party.can_enter()).is_true()
	assert_str(party.words).is_equal("The way in is closed for now.")
	GameApi.set_session("", "")
	GameApi.enabled = false


func test_the_camp_tells_a_player_the_party_sent_there_to_pack_once() -> void:
	assert_int(Profile.data.make_character(ClassRoster.shipped().find(&"knight"), 1)).is_equal(
		PlayerProfile.MakeRefusal.NONE
	)
	PartyPanel.sent_to_camp = true
	var hub: HubScreen = auto_free(load(HUB_SCENE).instantiate())
	add_child(hub)
	await get_tree().process_frame
	assert_str((hub.get_node("%Message") as PixelLabel).text).is_equal(PartyPanel.CAMP_NOTE)
	assert_bool(PartyPanel.sent_to_camp).is_false()


func test_the_party_does_not_send_anyone_anywhere_when_the_vault_is_silent() -> void:
	var menu: MainMenu = _menu()
	await get_tree().process_frame
	SceneRouter.last_requested_path = ""
	menu.choose(MainMenu.Entry.PARTY)
	await menu._enter_together()
	var party: PartyPanel = menu.get_node("%Party")
	assert_str(SceneRouter.last_requested_path).is_empty()
	assert_str(party.words).is_equal("The vault does not answer.")
	assert_bool(PartyPanel.sent_to_camp).is_false()
