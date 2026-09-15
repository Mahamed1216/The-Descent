extends GdUnitTestSuite
## Verifies the audio bus layout the gameplay sound categories depend on.

const EXPECTED_BUSES: Array[String] = ["Master", "Music", "Ambience", "Effects", "UI"]


func test_all_gameplay_buses_exist() -> void:
	for bus_name in EXPECTED_BUSES:
		(
			assert_int(AudioServer.get_bus_index(bus_name))
			. override_failure_message(
				"audio bus '%s' is missing from default_bus_layout.tres" % bus_name
			)
			. is_greater_equal(0)
		)


func test_bus_volume_round_trips() -> void:
	var original: float = AudioService.get_bus_volume("Effects")
	AudioService.set_bus_volume("Effects", 0.5)
	assert_float(AudioService.get_bus_volume("Effects")).is_equal_approx(0.5, 0.01)
	AudioService.set_bus_volume("Effects", original)


func test_bus_volume_is_clamped() -> void:
	var original: float = AudioService.get_bus_volume("UI")
	AudioService.set_bus_volume("UI", 5.0)
	assert_float(AudioService.get_bus_volume("UI")).is_equal_approx(1.0, 0.01)
	AudioService.set_bus_volume("UI", original)


func test_unknown_bus_is_ignored_not_created() -> void:
	AudioService.set_bus_volume("NoSuchBus", 0.5)
	assert_int(AudioServer.get_bus_index("NoSuchBus")).is_equal(-1)
	assert_float(AudioService.get_bus_volume("NoSuchBus")).is_equal_approx(0.0, 0.001)


func test_mute_round_trips() -> void:
	AudioService.set_bus_muted("Music", true)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))).is_true()
	AudioService.set_bus_muted("Music", false)
	assert_bool(AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))).is_false()
