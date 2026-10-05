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
		# Grid inventory. Rotation is what makes a 1x3 spear a placement decision
		# rather than a fixed cost.
		"rotate_item": [KEY_R],
		# Hub actions. Both spend currency, so both are deliberate presses rather
		# than anything that could happen by brushing a grid.
		"insure_item": [KEY_Q],
		"upgrade_item": [KEY_U],
		"organ_surgery": [KEY_O],
		"repair_item": [KEY_C],
		# Premium acts on the item in hand, decision 0040: binding, and the dyer's tray.
		"bind_item": [KEY_B],
		"dye_item": [KEY_Y],
		"map": [KEY_M],
		# Held to write the name over every item in sight, not only the near ones.
		"show_labels": [KEY_ALT],
		# Drinks a draught from the bag. The same key insures an item in the hub,
		# where there is nothing to drink, and a floor has nothing to insure.
		"drink": [KEY_Q],
		# Throws a rope up and climbs out, if one is carried; again to let go.
		"climb": [KEY_X],
		"pause": [KEY_ESCAPE],
		# Developer tools, used in debug builds only.
		"debug_visibility": [KEY_F3],
		"debug_reload_run": [KEY_F5],
	}

	# One attack button rather than two. A tap is a light swing and a hold is a
	# heavy one, so a separate heavy action would have nothing left to bind to.
	# Right mouse belongs entirely to the guard, which also opens the parry
	# window. The earlier map had attack_heavy and block both on right mouse,
	# which only worked while neither existed.
	var mouse_actions: Dictionary = {
		"attack": [MOUSE_BUTTON_LEFT],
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
