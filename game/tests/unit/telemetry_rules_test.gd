extends GdUnitTestSuite
## What leaves a machine as telemetry (decision 0063): nothing without a yes, nothing personal, and
## nothing that can fill a queue.


func test_folders_under_a_persons_name_go_with_the_name() -> void:
	var said: String = (
		TelemetryScrub
		. scrub(
			"open C:\\Users\\Ada Lovelace\\AppData\\Roaming\\x.cfg and /home/ada/.local/y and /Users/ada/z"
		)
	)
	assert_str(said).not_contains("Ada").not_contains("Lovelace").not_contains("ada")
	assert_str(said).contains("~\\AppData\\Roaming\\x.cfg").contains("~/.local/y").contains("~/z")


func test_addresses_keys_emails_and_network_addresses_are_taken_out() -> void:
	var address: String = "0x" + "ab12".repeat(10)
	var token: String = "eyJhbGciOiJIUzI1NiJ9" + "x".repeat(30) + ".payloadpayload12"
	var said: String = TelemetryScrub.scrub(
		(
			"wallet %s token %s mail ada@example.com from 192.168.1.20 hex %s"
			% [address, token, "0123456789abcdef".repeat(2)]
		)
	)
	assert_str(said).not_contains(address).not_contains(token).not_contains("ada@example.com")
	assert_str(said).not_contains("192.168.1.20").not_contains("0123456789abcdef")
	assert_str(said).contains("<address>").contains("<token>").contains("<email>").contains("<ip>")


func test_what_the_game_was_doing_is_kept() -> void:
	var where: String = "at: get_child (scene/main/node.cpp:1520)"
	var line: String = 'ERROR: Condition "p_index < 0" is true. ' + where
	assert_str(TelemetryScrub.scrub(line)).is_equal(line)


func test_a_log_is_cut_to_its_end_at_a_line() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index in 2000:
		lines.append("line %d of the log" % index)
	var cut: String = TelemetryScrub.tail("\n".join(lines), 1000)
	assert_int(cut.length()).is_less_equal(1000)
	assert_str(cut).starts_with("line ").ends_with("line 1999 of the log")


func test_only_plain_printable_text_is_sent() -> void:
	assert_str(TelemetryScrub.printable("a\nb\tc" + char(0x202E) + "d", 100)).is_equal("a?b?c?d")
	assert_int(TelemetryScrub.printable("x".repeat(400), 300).length()).is_equal(300)


func test_nothing_is_kept_without_a_yes() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	assert_bool(queue.add("run", {"depth": 1})).is_false()
	assert_bool(queue.add_error("oops", "a.gd:1")).is_false()
	assert_int(queue.size()).is_equal(0)
	queue.consented = true
	assert_bool(queue.add("run", {"depth": 1})).is_true()
	assert_int(queue.size()).is_equal(1)


func test_the_same_error_is_one_event_with_a_count() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	for _time in 5:
		queue.add_error("Invalid get index", "floor.gd:12 _ready")
	assert_int(queue.size()).is_equal(1)
	assert_int(int(queue.next_batch()[0]["data"]["count"])).is_equal(5)


func test_only_so_many_different_errors_are_kept_and_none_again_once_sent() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	for index in TelemetryQueue.ERRORS_MOST + 5:
		queue.add_error("error %d" % index, "a.gd:%d" % index)
	assert_int(queue.size()).is_equal(TelemetryQueue.ERRORS_MOST)
	queue.sent(queue.size())
	queue.add_error("error 0", "a.gd:0")
	assert_int(queue.size()).is_equal(0)


func test_batches_go_oldest_first_and_only_once_they_arrive() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	for index in TelemetryQueue.BATCH_MOST + 10:
		queue.add("performance", {"fps_mean": float(index)})
	var batch: Array[Dictionary] = queue.next_batch()
	assert_int(batch.size()).is_equal(TelemetryQueue.BATCH_MOST)
	assert_float(float(batch[0]["data"]["fps_mean"])).is_equal(0.0)
	# Not arrived: still held.
	assert_int(queue.size()).is_equal(TelemetryQueue.BATCH_MOST + 10)
	queue.sent(batch.size())
	assert_int(queue.size()).is_equal(10)


func test_the_queue_holds_only_so_many() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	for index in TelemetryQueue.HELD_MOST + 30:
		queue.add("performance", {"fps_mean": float(index)})
	assert_int(queue.size()).is_equal(TelemetryQueue.HELD_MOST)
	assert_float(float(queue.next_batch()[0]["data"]["fps_mean"])).is_equal(30.0)


func test_every_event_is_stamped_as_the_service_reads_a_time() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	queue.add("run", {"depth": 1})
	var at: String = str(queue.next_batch()[0]["at"])
	(
		assert_bool(
			(
				RegEx.create_from_string("^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\dZ$").search(at)
				!= null
			)
		)
		. is_true()
	)


func test_saying_no_lets_everything_go() -> void:
	var queue: TelemetryQueue = TelemetryQueue.new()
	queue.consented = true
	queue.add("run", {"depth": 1})
	queue.add_error("oops", "a.gd:1")
	queue.clear()
	assert_int(queue.size()).is_equal(0)
