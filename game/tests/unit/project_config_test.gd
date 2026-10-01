extends GdUnitTestSuite
## Guards the project settings that the design documents call nonnegotiable.
##
## The darkness rule and the pixel art rule are both partly enforced by project
## configuration. A future settings change that filled the screen with ambient
## light or blurred the pixel grid would be a regression against the design
## bible, so these values are asserted rather than trusted.

const REQUIRED_ACTIONS: Array[String] = [
	"move_up",
	"move_down",
	"move_left",
	"move_right",
	"sprint",
	"dodge",
	"interact",
	"torch_toggle",
	"torch_drop",
	"inventory",
	"rotate_item",
	"insure_item",
	"upgrade_item",
	"organ_surgery",
	"map",
	"pause",
	"attack",
	"block",
	"debug_visibility",
	"debug_reload_run",
]


func test_all_gameplay_actions_are_bound() -> void:
	for action in REQUIRED_ACTIONS:
		(
			assert_bool(InputMap.has_action(action))
			. override_failure_message("input action '%s' is missing from the input map" % action)
			. is_true()
		)


func test_every_action_has_at_least_one_event() -> void:
	for action in REQUIRED_ACTIONS:
		var events: Array[InputEvent] = InputMap.action_get_events(action)
		(
			assert_int(events.size())
			. override_failure_message("input action '%s' has no bound events" % action)
			. is_greater(0)
		)


func test_movement_keys_resolve_to_their_actions() -> void:
	# Verifies the generated bindings actually match real key events, rather
	# than only existing as entries in the settings file.
	var expected: Dictionary = {
		KEY_W: "move_up",
		KEY_S: "move_down",
		KEY_A: "move_left",
		KEY_D: "move_right",
		KEY_E: "interact",
		KEY_F: "torch_toggle",
	}
	for keycode in expected.keys():
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = keycode
		event.pressed = true
		(
			assert_bool(InputMap.event_is_action(event, expected[keycode]))
			. override_failure_message(
				"key %d does not trigger '%s'" % [keycode, expected[keycode]]
			)
			. is_true()
		)


func test_textures_use_nearest_neighbour_filtering() -> void:
	# Anything other than 0 blurs the pixel grid.
	var filter: int = int(
		ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)
	)
	assert_int(filter).is_equal(0)


func test_window_uses_integer_scaling() -> void:
	# Canvas items rather than one viewport, so the 3D floor is drawn at the display's own
	# resolution while the interface keeps its grid and whole number scaling; decision 0020.
	assert_str(str(ProjectSettings.get_setting("display/window/stretch/mode", ""))).is_equal(
		"canvas_items"
	)
	assert_str(str(ProjectSettings.get_setting("display/window/stretch/scale_mode", ""))).is_equal(
		"integer"
	)
	assert_str(str(ProjectSettings.get_setting("display/window/stretch/aspect", ""))).is_equal(
		"keep"
	)


func test_internal_resolution_is_the_agreed_pixel_grid() -> void:
	assert_int(int(ProjectSettings.get_setting("display/window/size/viewport_width", 0))).is_equal(
		960
	)
	assert_int(int(ProjectSettings.get_setting("display/window/size/viewport_height", 0))).is_equal(
		540
	)


func test_default_clear_colour_is_black() -> void:
	# Black space is part of the composition. An unlit area must read as black,
	# not as a lit background colour showing through.
	var clear: Color = ProjectSettings.get_setting(
		"rendering/environment/defaults/default_clear_color", Color.MAGENTA
	)
	assert_float(clear.r).is_equal_approx(0.0, 0.001)
	assert_float(clear.g).is_equal_approx(0.0, 0.001)
	assert_float(clear.b).is_equal_approx(0.0, 0.001)


func test_expected_autoloads_are_registered() -> void:
	for autoload_name in ["Log", "SaveService", "AudioService", "RunState", "SceneRouter"]:
		(
			assert_bool(ProjectSettings.has_setting("autoload/%s" % autoload_name))
			. override_failure_message("autoload '%s' is not registered" % autoload_name)
			. is_true()
		)


func test_main_scene_exists() -> void:
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	assert_str(main_scene).is_not_empty()
	(
		assert_bool(ResourceLoader.exists(main_scene))
		. override_failure_message("main scene '%s' cannot be loaded" % main_scene)
		. is_true()
	)


func test_project_version_matches_game_version_constant() -> void:
	assert_str(str(ProjectSettings.get_setting("application/config/version", ""))).is_equal(
		GameVersion.BUILD
	)
