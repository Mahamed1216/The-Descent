extends GdUnitTestSuite
## The wallet panel in the main menu (decision 0047): it opens from the menu, offers only what
## can be done offline when the game is offline, and at each step of a sign-in offers that step's
## buttons, with the code or the wallet drawn large. Signed in, it offers a name, and asks for one
## when a wallet signs in to an account that has none (decision 0052).

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"
const WALLET: String = "0x1234567890abcdef1234567890abcdef12345678"
const STARTED: Dictionary = {
	"device_code": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
	"user_code": "BCDF-GHJK",
	"verification_uri_complete": "http://127.0.0.1:8080/connect?code=BCDF-GHJK",
	"expires_in": 600,
	"interval": 3,
}

var _menu: MainMenu


func before_test() -> void:
	SceneRouter.enabled = false


func after_test() -> void:
	SceneRouter.enabled = true
	GameApi.set_session("", "")
	GameApi.enabled = false


func _open_menu() -> MainMenu:
	_menu = auto_free(load(MENU_SCENE).instantiate())
	add_child(_menu)
	await get_tree().process_frame
	return _menu


func _panel() -> WalletPanel:
	return _menu.get_node("%Wallet") as WalletPanel


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	_menu.call(&"_unhandled_input", event)


## Types [param letters] as the keyboard would, each key with its place on the keyboard, so W, S
## and E mean what they mean in the menu; "\b" is a backspace.
func _type(letters: String) -> void:
	for letter in letters:
		var key: InputEventKey = InputEventKey.new()
		key.pressed = true
		if letter == "\b":
			key.keycode = KEY_BACKSPACE
		else:
			key.keycode = letter.to_upper().unicode_at(0) as Key
			key.unicode = letter.unicode_at(0)
		key.physical_keycode = key.keycode
		_menu.call(&"_unhandled_input", key)


## Signed in, the panel open, and the account as the server would answer for it.
func _open_signed_in(account: Dictionary) -> WalletPanel:
	GameApi.enabled = true
	GameApi.set_session("test", "3f2a9c1e-0000-4000-8000-000000000000")
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	var panel: WalletPanel = _panel()
	panel.take_account(200, account)
	return panel


func test_the_menu_opens_it_and_escape_closes_it() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	assert_bool(_panel().visible).is_true()
	assert_bool(_menu.is_panel_open()).is_true()
	_press(&"ui_cancel")
	assert_bool(_panel().visible).is_false()
	assert_bool(_menu.is_panel_open()).is_false()


func test_offline_it_only_explains_and_offers_the_way_back() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	assert_array(_panel().actions()).is_equal([WalletPanel.Action.BACK])
	assert_str(" ".join(_panel().lines())).contains("offline")


func test_each_step_of_a_sign_in_offers_its_own_buttons() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	var panel: WalletPanel = _panel()

	panel.sign_in.take_started(201, STARTED, true)
	assert_array(panel.actions()).is_equal(
		[WalletPanel.Action.OPEN_AGAIN, WalletPanel.Action.CANCEL]
	)
	assert_str(panel.big_text()).is_equal("BCDF-GHJK")

	panel.sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": true})
	assert_array(panel.actions()).is_equal([WalletPanel.Action.CONFIRM, WalletPanel.Action.DECLINE])
	assert_str(panel.big_text()).is_equal("0x1234...5678")
	assert_str(" ".join(panel.lines())).contains("link")

	panel.sign_in.take_finish(200, {"wallet_address": WALLET, "linked": true})
	assert_array(panel.actions()).is_equal([WalletPanel.Action.BACK])
	assert_str(" ".join(panel.lines())).contains("Linked")


func test_a_failed_sign_in_can_start_again() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	var panel: WalletPanel = _panel()
	panel.sign_in.take_started(201, STARTED, false)
	panel.sign_in.take_poll(200, {"status": "expired"})
	assert_array(panel.actions()).is_equal(
		[WalletPanel.Action.START_AGAIN, WalletPanel.Action.BACK]
	)
	await panel.act(WalletPanel.Action.START_AGAIN)
	assert_int(panel.sign_in.stage).is_equal(WalletSignIn.Stage.IDLE)


func test_closing_while_waiting_ends_the_sign_in() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	var panel: WalletPanel = _panel()
	var sign_in: WalletSignIn = panel.sign_in
	sign_in.take_started(201, STARTED, false)
	panel.close()
	assert_bool(panel.visible).is_false()
	assert_int(sign_in.stage).is_equal(WalletSignIn.Stage.IDLE)


func test_every_buttons_words_fit_inside_it() -> void:
	for words: Variant in WalletPanel.ACTION_WORDS.values():
		var width: int = PixelText.width_of(str(words))
		(
			assert_bool(float(width) + 20.0 <= WalletPanel.BUTTON.x)
			. override_failure_message(str(words))
			. is_true()
		)


func test_the_whole_address_fits_on_the_plate() -> void:
	var whole: int = PixelText.width_of("0x" + "f".repeat(40))
	assert_bool(float(whole) <= WalletPanel.PLATE.size.x - 40.0).is_true()


func test_the_buttons_fit_inside_the_plate() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	var panel: WalletPanel = _panel()
	for index in 3:
		var box: Rect2 = panel.button_rect(index)
		assert_bool(WalletPanel.PLATE.encloses(box)).is_true()


func test_signed_in_it_offers_a_name_and_says_which_the_account_has() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": WALLET, "username": null})
	assert_array(panel.actions()).is_equal(
		[WalletPanel.Action.SIGN_IN, WalletPanel.Action.NAME, WalletPanel.Action.BACK]
	)
	assert_str(panel.words_for(WalletPanel.Action.NAME)).is_equal("CHOOSE MY NAME")
	assert_str(" ".join(panel.lines())).contains("Choose a name")

	panel.take_account(200, {"wallet_address": WALLET, "username": "Wanderer"})
	assert_str(panel.words_for(WalletPanel.Action.NAME)).is_equal("CHANGE MY NAME")
	assert_str(" ".join(panel.lines())).contains("see you as Wanderer")


func test_an_account_without_a_wallet_can_choose_one_too_and_four_buttons_fit() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": null, "username": null})
	(
		assert_array(panel.actions())
		. is_equal(
			[
				WalletPanel.Action.LINK,
				WalletPanel.Action.SIGN_IN,
				WalletPanel.Action.NAME,
				WalletPanel.Action.BACK,
			]
		)
	)
	for index in 4:
		assert_bool(WalletPanel.PLATE.encloses(panel.button_rect(index))).is_true()
	# The last stays clear of the hint along the bottom, and the first of the words above.
	assert_float(panel.button_rect(3).end.y).is_less_equal(WalletPanel.PLATE.end.y - 26.0)
	var words_end: float = (
		WalletPanel.PLATE.position.y + 48.0 + float(panel.lines().size() * GlyphPainter.LINE_HEIGHT)
	)
	assert_float(panel.button_rect(0).position.y).is_greater(words_end)


func test_a_wallet_signing_in_is_asked_for_a_name_only_if_its_account_has_none() -> void:
	var panel: WalletPanel = await _open_signed_in(
		{"wallet_address": WALLET, "username": "Wanderer"}
	)
	assert_bool(panel.ask_name_if_none()).is_false()
	assert_int(panel.naming.stage).is_equal(UsernameChoice.Stage.IDLE)

	panel.take_account(200, {"wallet_address": WALLET, "username": null})
	assert_bool(panel.ask_name_if_none()).is_true()
	assert_array(panel.actions()).is_equal([WalletPanel.Action.SAVE_NAME, WalletPanel.Action.LATER])
	assert_str(" ".join(panel.lines())).contains("Choose the name other players will see")


func test_an_account_the_server_has_not_answered_for_is_not_asked_for_a_name() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.WALLET)
	assert_bool(_panel().ask_name_if_none()).is_false()
	assert_int(_panel().naming.stage).is_equal(UsernameChoice.Stage.IDLE)


func test_a_name_is_typed_on_the_keyboard_and_keys_never_press_buttons_meanwhile() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": WALLET, "username": null})
	await panel.act(WalletPanel.Action.NAME)
	assert_array(panel.actions()).is_equal([WalletPanel.Action.SAVE_NAME, WalletPanel.Action.LATER])
	# Every stage the name passes through: a save, even one that fails at once, would show.
	var stages: Array[int] = []
	panel.naming.changed.connect(func() -> void: stages.append(panel.naming.stage))
	# Elsewhere S moves down the buttons, and E or a space presses one.
	_type("Sade ok\b_9")
	assert_str(panel.naming.typed).is_equal("Sadeo_9")
	assert_array(stages).not_contains([UsernameChoice.Stage.SAVING])
	assert_int(panel.get("_selected")).is_equal(0)
	assert_str(panel.big_text()).is_equal("Sadeo_9_")
	# Escape leaves the name, not the panel.
	_press(&"ui_cancel")
	assert_int(panel.naming.stage).is_equal(UsernameChoice.Stage.IDLE)
	assert_bool(panel.visible).is_true()


func test_a_refusal_shows_under_the_name_and_a_saved_name_is_the_accounts() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": WALLET, "username": null})
	await panel.act(WalletPanel.Action.NAME)
	_type("Ash")
	panel.naming.take_saved(409, {"error": "taken"})
	assert_str(panel.small_print()).is_equal("Somebody already has that name.")
	assert_array(panel.actions()).is_equal([WalletPanel.Action.SAVE_NAME, WalletPanel.Action.LATER])

	panel.naming.take_saved(200, {"username": "Ash"})
	assert_array(panel.actions()).is_equal([WalletPanel.Action.BACK])
	assert_str(panel.big_text()).is_equal("Ash")
	assert_str(" ".join(panel.lines())).contains("see you as Ash")
	assert_str(panel.words_for(WalletPanel.Action.NAME)).is_equal("CHANGE MY NAME")


func test_the_panel_will_not_close_while_a_name_is_saving() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": WALLET, "username": null})
	await panel.act(WalletPanel.Action.NAME)
	panel.naming.stage = UsernameChoice.Stage.SAVING
	assert_array(panel.actions()).is_empty()
	panel.close()
	assert_bool(panel.visible).is_true()


func test_a_name_asked_for_after_a_link_is_drawn_plain_not_as_good_news() -> void:
	var panel: WalletPanel = await _open_signed_in({"wallet_address": null, "username": null})
	panel.sign_in.take_started(201, STARTED, true)
	panel.sign_in.take_poll(200, {"status": "approved", "address": WALLET, "linking": true})
	panel.sign_in.take_finish(200, {"wallet_address": WALLET, "linked": true})
	assert_that(panel.ink()).is_equal(WalletPanel.COLOUR_GOOD)
	panel.take_account(200, {"wallet_address": WALLET, "username": null})
	panel.ask_name_if_none()
	assert_that(panel.ink()).is_equal(WalletPanel.COLOUR_TEXT)
	panel.naming.take_saved(200, {"username": "Ash"})
	assert_that(panel.ink()).is_equal(WalletPanel.COLOUR_GOOD)
