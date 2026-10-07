extends GdUnitTestSuite
## The wallet panel in the main menu (decision 0047): it opens from the menu, offers only what
## can be done offline when the game is offline, and at each step of a sign-in offers that step's
## buttons, with the code or the wallet drawn large.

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
