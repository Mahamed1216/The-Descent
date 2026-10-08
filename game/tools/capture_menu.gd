extends Node
## Captures the main menu, and each panel it opens: the settings on every tab, a key
## waiting to be rebound, the party, the wallet at each step of a link and of choosing a name,
## and the vault at each step of a withdrawal.
##
## Run windowed, because a headless process renders nothing:
##   tools\godot\Godot_v4.7.1-stable_win64_console.exe --path game \
##       res://tools/capture_menu.tscn -- --output-dir=<folder>

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"
const SETTLE_FRAMES: int = 30
const WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)

var _output_dir: String = "user://menu_captures"
var _menu: MainMenu = null


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			_output_dir = argument.trim_prefix("--output-dir=")
	_run()


func _run() -> void:
	DisplayServer.window_set_size(WINDOW_SIZE)
	DirAccess.make_dir_recursive_absolute(_output_dir)
	_menu = load(MENU_SCENE).instantiate()
	add_child(_menu)
	# Long enough for the candles to catch and the camera to start its drift.
	for second in 3:
		await _settle()
	await _capture("01_menu")
	_press(&"ui_down")
	_press(&"ui_down")
	await _settle()
	await _capture("02_menu_party_chosen")

	_menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = _menu.get_node("%Settings")
	await _settle()
	await _capture("03_settings_video")
	_press(&"ui_right")
	await _settle()
	await _capture("04_settings_audio")
	_press(&"ui_right")
	await _settle()
	await _capture("05_settings_controls")
	# Down to the first key, and choose it: the row waits for the new key.
	_press(&"ui_down")
	_press(&"ui_accept")
	await _settle()
	await _capture("06_settings_rebinding")
	settings.close()

	_menu.choose(MainMenu.Entry.PARTY)
	await _settle()
	await _capture("07_party")
	_menu.get_node("%Party").close()

	# How to play (decision 0060): the keys as bound, how the dark works, and the hints.
	_menu.choose(MainMenu.Entry.HOW_TO_PLAY)
	var how: HowToPlayPanel = _menu.get_node("%HowToPlay")
	await _settle()
	await _capture("07b_how_to_play_keys")
	how.show_page(HowToPlayPanel.Page.DARK)
	await _settle()
	await _capture("07c_how_to_play_dark")
	how.show_page(HowToPlayPanel.Page.HINTS)
	await _settle()
	await _capture("07d_how_to_play_hints")
	how.close()

	await _capture_first_run()

	await _capture_wallet()
	await _capture_vault()
	get_tree().quit(0)


## What a beta build asks before anyone goes down (decisions 0063 and 0064): the terms, an invite
## code, and telemetry, as a closed beta's server would have it for a new account; and the
## settings' PRIVACY page.
func _capture_first_run() -> void:
	var first_run: FirstRunPanel = _menu.get_node("%FirstRun")
	var status: Dictionary = {
		"invite_only": true,
		"invited": false,
		"terms_needed": true,
		"terms_version": "2026-10-08-draft",
		"minimum_age": 18,
	}
	Telemetry.available = true
	first_run.open(status)
	await _settle()
	await _capture("07e_first_run_terms")
	first_run.close()
	status["terms_needed"] = false
	first_run.open(status)
	first_run.type_code("7KQ2-M9PX-4TRB-HW8C")
	await _settle()
	await _capture("07f_first_run_invite")
	first_run.close()
	status["invited"] = true
	first_run.open(status)
	await _settle()
	await _capture("07g_first_run_telemetry")
	first_run.close()
	Telemetry.available = false

	_menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = _menu.get_node("%Settings")
	for _tab in SettingsPanel.Tab.PRIVACY:
		_press(&"ui_right")
	await _settle()
	await _capture("07h_settings_privacy")
	settings.close()


## The wallet panel (decision 0047): offline, signed in with no wallet, each step of a link, and
## then choosing a name (decision 0052), driven by answers the capture gives it rather than a
## server's.
func _capture_wallet() -> void:
	var wallet: WalletPanel = _menu.get_node("%Wallet")
	_menu.choose(MainMenu.Entry.WALLET)
	await _settle()
	await _capture("08_wallet_offline")
	wallet.close()

	# As though signed in on a device account: the panel asks the vault, which is nowhere, and
	# shows the account with no wallet linked.
	GameApi.enabled = true
	GameApi.set_session("capture", "3f2a9c1e-0000-4000-8000-000000000000")
	_menu.choose(MainMenu.Entry.WALLET)
	await _settle()
	await _capture("09_wallet_none_linked")

	(
		wallet
		. sign_in
		. take_started(
			201,
			{
				"device_code": "capturecapturecapturecapturecapturecapture1",
				"user_code": "BCDF-GHJK",
				"verification_uri_complete": "http://127.0.0.1:8080/connect?code=BCDF-GHJK",
				"expires_in": 600,
				"interval": 3,
			},
			true
		)
	)
	await _settle()
	await _capture("10_wallet_waiting")
	var signed: String = "0x8ba1f109551bd432803012645ac136ddd64dba72"
	wallet.sign_in.take_poll(200, {"status": "approved", "address": signed, "linking": true})
	await _settle()
	await _capture("11_wallet_confirm")
	wallet.sign_in.take_finish(200, {"wallet_address": signed, "linked": true})
	await _settle()
	await _capture("12_wallet_linked")

	# The account has no name, so the panel asks for one, as it does once a wallet signs in.
	wallet.take_account(200, {"wallet_address": signed, "username": null})
	wallet.ask_name_if_none()
	for letter in "Gravekeeper":
		wallet.naming.type_letter(letter)
	await _settle()
	await _capture("12a_wallet_name_typing")
	wallet.naming.take_saved(409, {"error": "taken"})
	await _settle()
	await _capture("12b_wallet_name_taken")
	wallet.naming.take_saved(200, {"username": "Gravekeeper"})
	await _settle()
	await _capture("12c_wallet_name_saved")
	wallet.close()
	_menu.choose(MainMenu.Entry.WALLET)
	wallet.take_account(200, {"wallet_address": signed, "username": "Gravekeeper"})
	await _settle()
	await _capture("12d_wallet_named")
	wallet.close()

	GameApi.set_session("", "")
	GameApi.enabled = false


## The vault panel (decision 0051): offline, the vault with a deposit and a withdrawal, and each
## step of a withdrawal, driven by answers the capture gives it rather than a server's.
func _capture_vault() -> void:
	var vault: VaultPanel = _menu.get_node("%Vault")
	_menu.choose(MainMenu.Entry.VAULT)
	await _settle()
	await _capture("13_vault_offline")
	vault.close()

	GameApi.enabled = true
	GameApi.set_session("capture", "3f2a9c1e-0000-4000-8000-000000000000")
	_menu.choose(MainMenu.Entry.VAULT)
	await _settle()
	var one: String = "000000000000000000"
	var book: VaultBook = vault.book
	(
		book
		. take_chain(
			200,
			{
				"vault": "0xefc1aB2475ACb7E60499Efb171D173be19928a05",
				"explorer": "https://explorer.testnet.chain.robinhood.com",
				"decimals": 18,
			}
		)
	)
	book.take_account(
		200,
		{"wallet_address": "0x70997970c51812dc3a010c7d01b50e0d17dc79c8", "username": "Gravekeeper"}
	)
	book.take_balance(
		200, {"balance": "48434" + one, "entry": {"held": "60700" + one, "required": "50000" + one}}
	)
	book.take_deposits(
		200, {"deposits": [{"amount": "50000" + one, "credited_at": "2026-10-07T14:08:31.018Z"}]}
	)
	(
		book
		. take_withdrawals(
			200,
			{
				"withdrawals":
				[
					{"amount": "700" + one, "status": "finished"},
					{"amount": "100" + one, "status": "cancelled"},
				],
				"rules": {"per_withdrawal": "100000", "per_day": "100000"},
				"withdrawn_today": "700" + one,
				"available": true,
			}
		)
	)
	await _settle()
	await _capture("14_vault")

	await vault.act(VaultPanel.Action.WITHDRAW)
	for digit in "1000":
		vault.flow.type_digit(digit)
	await _settle()
	await _capture("15_vault_choosing")
	vault.flow.review()
	await _settle()
	await _capture("16_vault_confirming")
	(
		vault
		. flow
		. take_asked(
			201,
			{
				"id": "dc7b27a4-c09a-4029-8504-a8dd4a32958d",
				"status": "awaiting_signature",
				"user_code": "BCDF-GHJK",
				"verification_uri_complete": "http://127.0.0.1:8080/withdraw?code=BCDF-GHJK",
			}
		)
	)
	await _settle()
	await _capture("17_vault_signing")
	var link: String = "https://explorer.testnet.chain.robinhood.com/tx/0x58ef5427"
	vault.flow.take_followed(200, {"status": "sent", "explorer_url": link})
	await _settle()
	await _capture("18_vault_sent")
	vault.flow.take_followed(200, {"status": "finished", "explorer_url": link})
	await _settle()
	await _capture("19_vault_arrived")
	vault.flow.stop_following()
	vault.close()

	GameApi.set_session("", "")
	GameApi.enabled = false


## Presses [param action] once, as the menu would take it from the keyboard. The menu hands
## it on to whichever panel is open.
func _press(action: StringName) -> void:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	_menu.call(&"_unhandled_input", event)


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_output_dir, label])
	print("captured %s" % label)
