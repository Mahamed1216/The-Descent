extends Node
## Captures the main menu, and each panel it opens: the settings on every tab, a key
## waiting to be rebound, and the party.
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
	get_tree().quit(0)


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
