extends GdUnitTestSuite
## The player's settings as data: read back exactly as written, and never trusted to hold
## a value the game cannot use.


func test_settings_come_back_as_they_were_written() -> void:
	var settings: GameSettings = GameSettings.new()
	settings.window_mode = GameSettings.WindowMode.BORDERLESS
	settings.vsync = false
	settings.frame_cap = 60
	settings.view_3d = false
	settings.quality = GameSettings.Quality.LOW
	settings.master_volume = 0.5
	settings.bindings[&"interact"] = [{"key": KEY_F}]
	var again: GameSettings = GameSettings.from_dictionary(settings.to_dictionary())
	assert_int(again.window_mode).is_equal(GameSettings.WindowMode.BORDERLESS)
	assert_bool(again.vsync).is_false()
	assert_int(again.frame_cap).is_equal(60)
	assert_bool(again.view_3d).is_false()
	assert_int(again.quality).is_equal(GameSettings.Quality.LOW)
	assert_float(again.master_volume).is_equal(0.5)
	assert_array(again.bindings[&"interact"]).is_equal([{"key": KEY_F}])


func test_a_value_out_of_range_falls_back_to_something_usable() -> void:
	var read: GameSettings = GameSettings.from_dictionary(
		{"window_mode": 9, "frame_cap": 75, "quality": -3, "master_volume": 4.0}
	)
	assert_int(read.window_mode).is_between(0, GameSettings.WindowMode.size() - 1)
	assert_int(read.frame_cap).is_equal(0)
	assert_int(read.quality).is_between(0, GameSettings.Quality.size() - 1)
	assert_float(read.master_volume).is_equal(1.0)


func test_a_file_edited_by_hand_with_the_wrong_kinds_of_value_is_still_read() -> void:
	var read: GameSettings = (
		GameSettings
		. from_dictionary(
			{
				"window_mode": "huge",
				"vsync": "yes",
				"frame_cap": [60],
				"quality": {},
				"master_volume": "loud",
				"bindings": {"interact": [{"key": "F"}, {"key": 70.0}, "E"]},
			}
		)
	)
	assert_int(read.window_mode).is_equal(GameSettings.WindowMode.WINDOWED)
	assert_bool(read.vsync).is_true()
	assert_int(read.frame_cap).is_equal(0)
	assert_int(read.quality).is_equal(GameSettings.Quality.HIGH)
	assert_float(read.master_volume).is_equal(1.0)
	# JSON writes 70 as 70.0; it comes back as the whole number it was.
	assert_array(read.bindings[&"interact"]).is_equal([{"key": KEY_F}])


func test_only_keys_a_player_may_rebind_are_kept() -> void:
	var read: GameSettings = (
		GameSettings
		. from_dictionary(
			{
				"bindings":
				{
					"interact": [{"key": KEY_F}],
					"debug_reload_run": [{"key": KEY_K}],
					"attack": [{"nonsense": 1}],
				}
			}
		)
	)
	assert_bool(read.bindings.has(&"interact")).is_true()
	assert_bool(read.bindings.has(&"debug_reload_run")).is_false()
	assert_bool(read.bindings.has(&"attack")).is_false()


func test_keys_and_mouse_buttons_survive_being_written_down() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_T
	var again: InputEventKey = (
		GameSettings.event_from_data(GameSettings.event_to_data(key)) as InputEventKey
	)
	assert_int(again.physical_keycode).is_equal(KEY_T)

	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_RIGHT
	var back: InputEventMouseButton = (
		GameSettings.event_from_data(GameSettings.event_to_data(button)) as InputEventMouseButton
	)
	assert_int(back.button_index).is_equal(MOUSE_BUTTON_RIGHT)
	assert_str(GameSettings.describe_event(back)).is_equal("Right mouse")


func test_the_belt_comes_back_as_written_and_anything_else_is_emptied() -> void:
	var settings: GameSettings = GameSettings.new()
	assert_array(settings.belt).is_equal(GameSettings.DEFAULT_BELT)
	settings.belt[3] = &"skeleton_key"
	var again: GameSettings = GameSettings.from_dictionary(settings.to_dictionary())
	assert_str(String(again.belt[3])).is_equal("skeleton_key")

	var read: GameSettings = GameSettings.from_dictionary({"belt": [12, "climbing_rope"]})
	assert_str(String(read.belt[0])).is_empty()
	assert_str(String(read.belt[1])).is_equal("climbing_rope")
	assert_str(String(read.belt[2])).is_empty()
	assert_int(read.belt.size()).is_equal(GameSettings.BELT_SIZE)


func test_every_belt_slot_has_a_key_a_player_may_rebind() -> void:
	assert_int(GameSettings.BELT_KEYS.size()).is_equal(GameSettings.BELT_SIZE)
	for action in GameSettings.BELT_KEYS:
		assert_bool(GameSettings.BINDABLE.has(action)).is_true()


func test_every_bindable_action_exists_and_has_a_name() -> void:
	for action in GameSettings.BINDABLE:
		assert_bool(InputMap.has_action(action)).is_true()
		assert_bool(GameSettings.ACTION_NAMES.has(action)).is_true()


func test_the_hints_told_and_whether_hints_are_on_come_back_as_written() -> void:
	var settings: GameSettings = GameSettings.new()
	assert_bool(settings.hints_enabled).is_true()
	assert_array(settings.hints_seen).is_empty()
	settings.hints_enabled = false
	settings.hints_seen.assign([HintBook.TORCH, HintBook.GATE])
	var again: GameSettings = GameSettings.from_dictionary(settings.to_dictionary())
	assert_bool(again.hints_enabled).is_false()
	assert_array(again.hints_seen).contains_exactly([HintBook.TORCH, HintBook.GATE])


func test_a_hand_written_file_can_name_only_hints_the_game_has_and_each_once() -> void:
	var read: GameSettings = GameSettings.from_dictionary(
		{"hints_enabled": "yes", "hints_seen": ["torch", "torch", "nothing", 4, "death"]}
	)
	assert_bool(read.hints_enabled).is_true()
	assert_array(read.hints_seen).contains_exactly([HintBook.TORCH, HintBook.DEATH])
	var none: GameSettings = GameSettings.from_dictionary({"hints_seen": "torch"})
	assert_array(none.hints_seen).is_empty()
