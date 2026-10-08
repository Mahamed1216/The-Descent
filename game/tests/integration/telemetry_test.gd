extends GdUnitTestSuite
## Telemetry as the player meets it (decision 0063): asked once, nothing sent before a yes,
## everything let go at a no, a crash reported from the log of a session that never closed, and
## the answer kept in the settings and changeable from the PRIVACY page.

const MENU_SCENE: String = "res://src/scenes/ui/main_menu.tscn"

## What the fake service was sent: [path, payload] each.
var _sent: Array = []


func before_test() -> void:
	SceneRouter.enabled = false
	_sent.clear()
	Telemetry.available = true
	Telemetry.sender = func(path: String, payload: Dictionary) -> bool:
		_sent.append([path, payload])
		return true
	Settings.change(GameSettings.new())
	Telemetry.apply_consent()


func after_test() -> void:
	SceneRouter.enabled = true
	Settings.change(GameSettings.new())
	Telemetry.available = false
	Telemetry.sender = Callable()
	Telemetry.apply_consent()
	Telemetry.set("_session_noted", false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Telemetry.CRASH_PATH))


func test_nothing_is_sent_before_the_player_answers() -> void:
	assert_bool(Telemetry.is_asked()).is_false()
	Telemetry.note_run("died", 2, "forgotten_catacombs", 300, false)
	await Telemetry.send_now()
	assert_array(_sent).is_empty()


func test_a_yes_sends_the_session_and_each_runs_end() -> void:
	Telemetry.answer(true)
	assert_int(Settings.data.telemetry_consent).is_equal(GameSettings.TelemetryConsent.YES)
	Telemetry.note_run("extracted", 3, "plague_warrens", 640, true)
	await get_tree().process_frame
	await Telemetry.send_now()
	var kinds: Array = []
	for request: Array in _sent:
		assert_str(str(request[0])).is_equal("/v1/telemetry")
		assert_str(str(request[1]["build"])).is_equal(GameVersion.BUILD)
		(
			assert_bool(
				(
					RegEx.create_from_string("^[0-9a-f]{32}$").search(str(request[1]["install"]))
					!= null
				)
			)
			. is_true()
		)
		for event: Dictionary in request[1]["events"]:
			kinds.append(event["kind"])
	assert_array(kinds).contains(["session", "run"])


func test_what_is_sent_names_nobody() -> void:
	Telemetry.answer(true)
	Telemetry.note_run("died", 1, "forgotten_catacombs", 12, false)
	await get_tree().process_frame
	await Telemetry.send_now()
	var text: String = JSON.stringify(_sent)
	assert_str(text).not_contains(GameApi.install_id())
	assert_str(text).not_contains("account")


func test_a_no_lets_everything_go_and_sends_nothing_more() -> void:
	Telemetry.answer(true)
	Telemetry.answer(false)
	_sent.clear()
	Telemetry.note_run("died", 1, "forgotten_catacombs", 12, false)
	await Telemetry.send_now()
	assert_array(_sent).is_empty()
	assert_int(Settings.data.telemetry_consent).is_equal(GameSettings.TelemetryConsent.NO)


func test_a_crash_is_made_from_the_log_scrubbed_and_sent_only_after_a_yes() -> void:
	var log_text: String = (
		"Godot Engine v4.7.1\nloading C:\\Users\\Ada\\AppData\\x\n"
		+ "ERROR: Invalid access to property at floor.gd:42\n"
	)
	var report: Dictionary = Telemetry.crash_from_log(log_text)
	assert_str(str(report["summary"])).starts_with("ERROR: Invalid access")
	assert_str(str(report["log_tail"])).not_contains("Ada")
	# Waiting on disk, as a crash found on starting is, until the player answers.
	var file: FileAccess = FileAccess.open(Telemetry.CRASH_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(report))
	file.close()
	Telemetry.apply_consent()
	await get_tree().process_frame
	assert_array(_sent).is_empty()
	Telemetry.answer(true)
	await get_tree().process_frame
	await get_tree().process_frame
	var crashes: Array = _sent.filter(
		func(request: Array) -> bool: return request[0] == "/v1/telemetry/crash"
	)
	assert_int(crashes.size()).is_equal(1)
	assert_bool(FileAccess.file_exists(Telemetry.CRASH_PATH)).is_false()


func test_a_crash_waiting_is_thrown_away_at_a_no() -> void:
	var file: FileAccess = FileAccess.open(Telemetry.CRASH_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(Telemetry.crash_from_log("ERROR: x")))
	file.close()
	Telemetry.answer(false)
	assert_bool(FileAccess.file_exists(Telemetry.CRASH_PATH)).is_false()
	assert_array(_sent).is_empty()


func test_the_answer_is_kept_and_a_file_cannot_invent_one() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.telemetry_consent = GameSettings.TelemetryConsent.NO
	var again: GameSettings = GameSettings.from_dictionary(settings.to_dictionary())
	assert_int(again.telemetry_consent).is_equal(GameSettings.TelemetryConsent.NO)
	var odd: GameSettings = GameSettings.from_dictionary({"telemetry_consent": 7})
	assert_int(odd.telemetry_consent).is_equal(GameSettings.TelemetryConsent.UNASKED)


func test_the_menu_asks_once_and_escape_asks_again_later() -> void:
	var menu: MainMenu = auto_free(load(MENU_SCENE).instantiate())
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: FirstRunPanel = menu.get_node("%FirstRun")
	assert_bool(panel.visible).is_true()
	assert_int(panel.get_step()).is_equal(FirstRunPanel.Step.TELEMETRY)
	var cancel: InputEventAction = InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	panel.handle(cancel)
	assert_bool(panel.visible).is_false()
	assert_bool(Telemetry.is_asked()).is_false()
	assert_bool(FirstRunPanel.needed()).is_true()
	panel.open()
	panel.choose(1)
	assert_bool(panel.visible).is_false()
	assert_int(Settings.data.telemetry_consent).is_equal(GameSettings.TelemetryConsent.NO)
	assert_bool(FirstRunPanel.needed()).is_false()


func test_privacy_in_the_settings_changes_the_answer() -> void:
	var menu: MainMenu = auto_free(load(MENU_SCENE).instantiate())
	add_child(menu)
	await get_tree().process_frame
	Telemetry.answer(false)
	menu.get_node("%FirstRun").close()
	menu.choose(MainMenu.Entry.SETTINGS)
	var settings: SettingsPanel = menu.get_node("%Settings")
	var right: InputEventAction = InputEventAction.new()
	right.action = &"ui_right"
	right.pressed = true
	for _tab in SettingsPanel.Tab.PRIVACY:
		settings.handle(right)
	assert_int(settings.get_tab()).is_equal(SettingsPanel.Tab.PRIVACY)
	assert_str(str(settings.rows()[0][1])).is_equal("Not sent")
	var down: InputEventAction = InputEventAction.new()
	down.action = &"ui_down"
	down.pressed = true
	settings.handle(down)
	settings.handle(right)
	assert_int(Settings.data.telemetry_consent).is_equal(GameSettings.TelemetryConsent.YES)
	assert_str(str(settings.rows()[0][1])).is_equal("Sent")
