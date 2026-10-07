extends GdUnitTestSuite
## The vault panel in the main menu (decision 0051): it opens from the menu, explains itself
## offline, shows the vault and its warnings online, and at each step of a withdrawal offers that
## step's buttons, with the amount or the code drawn large.

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"
const ONE: String = "000000000000000000"
const WALLET: String = "0x70997970c51812dc3a010c7d01b50e0d17dc79c8"
const VAULT: String = "0xefc1ab2475acb7e60499efb171d173be19928a05"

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


func _panel() -> VaultPanel:
	return _menu.get_node("%Vault") as VaultPanel


func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	_menu.call(&"_unhandled_input", event)


## Types [param letter] as the keyboard would: a digit, or a backspace for "\b".
func _type(letter: String) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	if letter == "\b":
		key.keycode = KEY_BACKSPACE
	else:
		key.unicode = letter.unicode_at(0)
	_menu.call(&"_unhandled_input", key)


## Signed in, the panel open, and the book filled as the server would fill it.
func _open_vault() -> VaultPanel:
	GameApi.enabled = true
	GameApi.set_session("test", "3f2a9c1e-0000-4000-8000-000000000000")
	await _open_menu()
	_menu.choose(MainMenu.Entry.VAULT)
	var book: VaultBook = _panel().book
	book.take_chain(200, {"vault": VAULT, "explorer": "https://explorer.example", "decimals": 18})
	book.take_account(200, {"wallet_address": WALLET})
	book.take_balance(
		200, {"balance": "48500" + ONE, "entry": {"held": "60000" + ONE, "required": "50000" + ONE}}
	)
	book.take_deposits(
		200, {"deposits": [{"amount": "50000" + ONE, "credited_at": "2026-10-07T14:08:31.018Z"}]}
	)
	(
		book
		. take_withdrawals(
			200,
			{
				"withdrawals": [{"amount": "1000" + ONE, "status": "finished"}],
				"rules": {"per_withdrawal": "100000", "per_day": "100000"},
				"withdrawn_today": "0",
				"available": true,
			}
		)
	)
	return _panel()


func test_the_menu_opens_it_and_escape_closes_it() -> void:
	await _open_menu()
	assert_int(MainMenu.HINTS.size()).is_equal(MainMenu.ENTRIES.size())
	_menu.choose(MainMenu.Entry.VAULT)
	assert_bool(_panel().visible).is_true()
	assert_bool(_menu.is_panel_open()).is_true()
	_press(&"ui_cancel")
	assert_bool(_panel().visible).is_false()


func test_offline_it_only_explains_and_offers_the_way_back() -> void:
	await _open_menu()
	_menu.choose(MainMenu.Entry.VAULT)
	assert_array(_panel().actions()).is_equal([VaultPanel.Action.BACK])
	assert_str(" ".join(_panel().lines())).contains("offline")


func test_online_it_shows_the_vault_its_lists_and_its_warnings() -> void:
	var panel: VaultPanel = await _open_vault()
	assert_bool(panel.showing_vault()).is_true()
	(
		assert_array(panel.actions())
		. is_equal(
			[
				VaultPanel.Action.WITHDRAW,
				VaultPanel.Action.COPY,
				VaultPanel.Action.EXPLORER,
				VaultPanel.Action.REFRESH,
				VaultPanel.Action.BACK,
			]
		)
	)
	assert_str(panel.deposit_rows()[0]).is_equal(" 50,000  2026-10-07 14:08")
	assert_str(panel.withdrawal_rows()[0]).is_equal("  1,000  arrived")
	var warned: String = panel.warnings()
	assert_str(warned).contains("from your linked wallet only")
	assert_str(warned).contains("Keep 50,000 in your wallet")
	assert_str(warned).contains("you may deposit 10,000 and still go down")
	assert_str(warned).contains("final")


func test_a_withdrawal_is_typed_and_confirmed_in_two_clicks() -> void:
	var panel: VaultPanel = await _open_vault()
	await panel.act(VaultPanel.Action.WITHDRAW)
	assert_int(panel.flow.stage).is_equal(VaultFlow.Stage.CHOOSING)
	assert_array(panel.actions()).is_equal(
		[VaultPanel.Action.REVIEW, VaultPanel.Action.MOST, VaultPanel.Action.CANCEL]
	)
	for letter in "10005":
		_type(letter)
	_type("\b")
	assert_str(panel.flow.amount).is_equal("1000")
	assert_str(panel.big_text()).is_equal("1,000_")
	assert_str(panel.words_for(VaultPanel.Action.REVIEW)).is_equal("WITHDRAW 1,000")

	_press(&"ui_accept")
	assert_int(panel.flow.stage).is_equal(VaultFlow.Stage.CONFIRMING)
	assert_array(panel.actions()).is_equal([VaultPanel.Action.CONFIRM, VaultPanel.Action.DECLINE])
	assert_str(panel.big_text()).is_equal("1,000")
	# Escape backs out of the withdrawal, not out of the vault.
	_press(&"ui_cancel")
	assert_int(panel.flow.stage).is_equal(VaultFlow.Stage.NONE)
	assert_bool(panel.visible).is_true()


func test_a_withdrawal_that_cannot_begin_says_why() -> void:
	var panel: VaultPanel = await _open_vault()
	panel.book.available = false
	await panel.act(VaultPanel.Action.WITHDRAW)
	assert_int(panel.flow.stage).is_equal(VaultFlow.Stage.NONE)
	assert_str(panel.book.words).contains("not open just now")


func test_each_step_of_a_withdrawal_offers_its_own_buttons() -> void:
	var panel: VaultPanel = await _open_vault()
	panel.flow.amount = "1000"
	(
		panel
		. flow
		. take_asked(
			201,
			{
				"id": "dc7b27a4-c09a-4029-8504-a8dd4a32958d",
				"user_code": "BCDF-GHJK",
				"verification_uri_complete": "http://127.0.0.1:8080/withdraw?code=BCDF-GHJK",
			}
		)
	)
	assert_array(panel.actions()).is_equal([VaultPanel.Action.OPEN_AGAIN, VaultPanel.Action.STOP])
	assert_str(panel.big_text()).is_equal("BCDF-GHJK")

	panel.flow.take_followed(200, {"status": "approved"})
	assert_array(panel.actions()).is_equal([VaultPanel.Action.VAULT])
	panel.flow.take_followed(
		200, {"status": "sent", "explorer_url": "https://explorer.example/tx/0x58ef"}
	)
	assert_array(panel.actions()).is_equal([VaultPanel.Action.TRANSACTION, VaultPanel.Action.VAULT])
	assert_str(panel.small_print()).is_equal("Status: sent")
	panel.flow.take_followed(
		200, {"status": "finished", "explorer_url": "https://explorer.example/tx/0x58ef"}
	)
	assert_str(" ".join(panel.lines())).contains("Arrived")
	assert_array(panel.actions()).is_equal([VaultPanel.Action.TRANSACTION, VaultPanel.Action.VAULT])


func test_every_buttons_words_fit_inside_it() -> void:
	var said: Array = VaultPanel.ACTION_WORDS.values()
	said.append("WITHDRAW 100,000")
	for words: Variant in said:
		var width: int = PixelText.width_of(str(words))
		(
			assert_bool(float(width) + 20.0 <= VaultPanel.BUTTON.x)
			. override_failure_message(str(words))
			. is_true()
		)


func test_the_buttons_the_lists_and_the_address_fit_on_the_plate() -> void:
	var panel: VaultPanel = await _open_vault()
	for index in 6:
		assert_bool(VaultPanel.PLATE.encloses(panel.button_rect(index))).is_true()
	for index in VaultPanel.LIST_ROWS:
		assert_bool(VaultPanel.PLATE.encloses(panel.row_rect(false, index))).is_true()
		assert_bool(VaultPanel.PLATE.encloses(panel.row_rect(true, index))).is_true()
	var longest: String = "100,000  %s" % "a person looks"
	assert_bool(float(PixelText.width_of(longest)) <= 360.0).is_true()
	var address: float = float(PixelText.width_of("0x" + "f".repeat(40)))
	assert_bool(VaultPanel.VALUE_AT + address <= VaultPanel.PLATE.size.x - 40.0).is_true()
	# The warnings end above the buttons.
	var warned: int = PixelText.wrap(panel.warnings(), int(VaultPanel.PLATE.size.x) - 40).size()
	var below: float = (
		VaultPanel.LIST_TOP + float(VaultPanel.LIST_ROWS + 1) * GlyphPainter.LINE_HEIGHT + 12.0
	)
	var bottom: float = below + float(warned * GlyphPainter.LINE_HEIGHT)
	assert_bool(bottom <= panel.button_rect(0).position.y).is_true()
