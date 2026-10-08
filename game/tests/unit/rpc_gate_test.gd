extends GdUnitTestSuite
## How often each machine may ask the instance server for each thing (decision 0059): so many a
## second and so many at once, each kind and each machine apart; and a machine refused a hundred
## times in five seconds is flooding.


func test_a_burst_passes_and_then_the_rate_holds() -> void:
	var gate: RpcGate = RpcGate.new()
	var passed: int = 0
	for index in 20:
		if gate.allow(7, &"use", 10.0):
			passed += 1
	# Eight at once, for using things.
	assert_int(passed).is_equal(8)
	# Four a second come back.
	assert_bool(gate.allow(7, &"use", 10.3)).is_true()
	assert_bool(gate.allow(7, &"use", 10.3)).is_false()


func test_each_kind_and_each_machine_has_an_allowance_of_its_own() -> void:
	var gate: RpcGate = RpcGate.new()
	for index in 10:
		gate.allow(7, &"use", 1.0)
	assert_bool(gate.allow(7, &"use", 1.0)).is_false()
	assert_bool(gate.allow(7, &"drop", 1.0)).is_true()
	assert_bool(gate.allow(8, &"use", 1.0)).is_true()


func test_a_voice_has_room_for_speech_and_no_more() -> void:
	var gate: RpcGate = RpcGate.new()
	var passed: int = 0
	# Two seconds of speech at fifty frames a second, as it comes.
	for frame in 100:
		if gate.allow(7, &"voice", float(frame) * 0.02):
			passed += 1
	assert_int(passed).is_equal(100)


func test_a_machine_refused_a_hundred_times_in_five_seconds_is_flooding() -> void:
	var gate: RpcGate = RpcGate.new()
	for index in 100:
		gate.allow(7, &"leave", 1.0)
	assert_bool(gate.is_flooding(7)).is_false()
	for index in 10:
		gate.allow(7, &"leave", 1.0)
	assert_bool(gate.is_flooding(7)).is_true()
	assert_bool(gate.is_flooding(8)).is_false()
	gate.forget(7)
	assert_bool(gate.is_flooding(7)).is_false()


func test_refusals_spread_thin_are_not_flooding() -> void:
	var gate: RpcGate = RpcGate.new()
	# Ninety refusals in each of many windows, never a hundred in one.
	for window in 6:
		for index in 95:
			gate.allow(7, &"invite", float(window) * 6.0)
	assert_bool(gate.is_flooding(7)).is_false()
