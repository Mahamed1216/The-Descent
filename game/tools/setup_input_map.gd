extends SceneTree
## One shot generator for the project input map.
##
## Run from the repository root:
##   tools/godot/Godot_v4.7.1-stable_win64_console.exe --headless --path game \
##       --script res://tools/setup_input_map.gd
##
## Writing the input map through the engine keeps project.godot canonical and
## stops hand written key codes from drifting out of the engine's Key enum.
## Re-run this after changing a binding, then commit the resulting project.godot.

const DEADZONE: float = 0.2


func _initialize() -> void:
	# Movement: eight directions come from combining these four axes.
	var key_actions: Dictionary = {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		# Stamina consumers.
		"sprint": [KEY_SHIFT],
		"dodge": [KEY_SPACE],
		# Doors, containers, levers and extraction points.
		"interact": [KEY_E],
		# Light handling. Darkness is a system, so torch control is a primary bind.
		"torch_toggle": [KEY_F],
		"torch_drop": [KEY_G],
		# Screens.
		"inventory": [KEY_TAB, KEY_I],
		"map": [KEY_M],
		"pause": [KEY_ESCAPE],
		# Developer tools, used in debug builds only.
		"debug_visibility": [KEY_F3],
		"debug_reload_run": [KEY_F5],
	}

	var mouse_actions: Dictionary = {
		"attack_light": [MOUSE_BUTTON_LEFT],
		"attack_heavy": [MOUSE_BUTTON_RIGHT],
		"block": [MOUSE_BUTTON_RIGHT],
	}

	for action_name in key_actions.keys():
		var events: Array = []
		for keycode in key_actions[action_name]:
			var event: InputEventKey = InputEventKey.new()
			event.physical_keycode = keycode
			events.append(event)
		_write_action(action_name, events)

	for action_name in mouse_actions.keys():
		var events: Array = []
		for button in mouse_actions[action_name]:
			var event: InputEventMouseButton = InputEventMouseButton.new()
			event.button_index = button
			events.append(event)
		_write_action(action_name, events)

	var saved: Error = ProjectSettings.save()
	if saved != OK:
		push_error("failed to save project settings: %d" % saved)
		quit(1)
		return

	print("input map written with %d actions" % (key_actions.size() + mouse_actions.size()))
	quit(0)


func _write_action(action_name: String, events: Array) -> void:
	ProjectSettings.set_setting("input/%s" % action_name, {"deadzone": DEADZONE, "events": events})
