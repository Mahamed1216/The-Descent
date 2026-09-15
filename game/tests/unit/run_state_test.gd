extends GdUnitTestSuite
## Guards run lifecycle and the rule that every run records a reproducible seed.


func before_test() -> void:
	RunState.reset()


func after_test() -> void:
	RunState.reset()


func test_starting_a_run_records_the_seed() -> void:
	RunState.start_run(555)
	assert_int(RunState.run_seed).is_equal(555)
	assert_int(RunState.floor_number).is_equal(1)
	assert_bool(RunState.extracted).is_false()
	assert_int(RunState.phase).is_equal(RunState.Phase.IN_RUN)


func test_run_started_signal_carries_the_seed() -> void:
	# Autoloads outlive the test, so signal monitoring must not auto free them.
	var monitor: Object = monitor_signals(RunState, false)
	RunState.start_run(4242)
	await assert_signal(monitor).is_emitted("run_started", [4242])


func test_descend_increments_the_floor() -> void:
	RunState.start_run(1)
	RunState.descend()
	RunState.descend()
	assert_int(RunState.floor_number).is_equal(3)


func test_descend_outside_a_run_is_ignored() -> void:
	RunState.descend()
	assert_int(RunState.floor_number).is_equal(0)
	assert_int(RunState.phase).is_equal(RunState.Phase.IDLE)


func test_ending_a_run_records_the_outcome() -> void:
	RunState.start_run(7)
	RunState.end_run(true)
	assert_bool(RunState.extracted).is_true()
	assert_int(RunState.phase).is_equal(RunState.Phase.ENDED)


func test_ending_twice_does_not_flip_the_outcome() -> void:
	RunState.start_run(7)
	RunState.end_run(true)
	RunState.end_run(false)
	assert_bool(RunState.extracted).is_true()


func test_rng_for_is_reproducible_across_runs_with_the_same_seed() -> void:
	RunState.start_run(31337)
	var first: Array[int] = []
	var rng_a: DeterministicRng = RunState.rng_for("layout")
	for i in 16:
		first.append(rng_a.next_int(0, 9999))

	RunState.reset()
	RunState.start_run(31337)
	var second: Array[int] = []
	var rng_b: DeterministicRng = RunState.rng_for("layout")
	for i in 16:
		second.append(rng_b.next_int(0, 9999))

	assert_array(second).is_equal(first)


func test_rng_for_floor_differs_per_floor() -> void:
	RunState.start_run(900)
	var floor_one: DeterministicRng = RunState.rng_for_floor("layout")
	RunState.descend()
	var floor_two: DeterministicRng = RunState.rng_for_floor("layout")

	var matches: int = 0
	for i in 32:
		if floor_one.next_int(0, 1_000_000) == floor_two.next_int(0, 1_000_000):
			matches += 1
	assert_int(matches).is_less(4)


func test_rng_for_outside_a_run_returns_null() -> void:
	assert_object(RunState.rng_for("layout")).is_null()


func test_snapshot_reports_current_state() -> void:
	RunState.start_run(64)
	RunState.descend()
	var snapshot: Dictionary = RunState.to_dictionary()
	assert_int(int(snapshot["run_seed"])).is_equal(64)
	assert_int(int(snapshot["floor_number"])).is_equal(2)
	assert_bool(snapshot["extracted"]).is_false()
