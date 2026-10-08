extends GdUnitTestSuite
## What each player is saying aloud, as an instance server keeps it (decision 0058): sixty frames a
## second at most, and each thing said under a number of its own that says nothing of who said it.


func test_nobody_sends_more_than_sixty_frames_a_second() -> void:
	var traffic: VoiceTraffic = VoiceTraffic.new()
	var passed: int = 0
	for index in 200:
		if traffic.allow("ash", 10.0 + float(index) * 0.001):
			passed += 1
	assert_int(passed).is_equal(VoiceRules.PACKETS_A_SECOND)
	# Another player has an allowance of their own, and the next second brings a new one.
	assert_bool(traffic.allow("birch", 10.1)).is_true()
	assert_bool(traffic.allow("ash", 11.05)).is_true()


func test_each_thing_said_has_a_number_of_its_own_below_nought() -> void:
	var traffic: VoiceTraffic = VoiceTraffic.new()
	var first: int = traffic.utterance("ash", 0, 1.0)
	assert_int(first).is_less(0)
	assert_int(traffic.utterance("ash", 1, 1.02)).is_equal(first)
	assert_int(traffic.utterance("ash", 2, 1.04)).is_equal(first)
	# After a pause, or begun again from the start, it is something new.
	var after_pause: int = traffic.utterance("ash", 3, 1.04 + VoiceRules.PAUSE_SECONDS + 0.1)
	assert_int(after_pause).is_not_equal(first)
	var begun_again: int = traffic.utterance("ash", 0, 1.7)
	assert_int(begun_again).is_not_equal(after_pause)
	# Another player's voice is never under the same number.
	assert_int(traffic.utterance("birch", 0, 1.7)).is_not_equal(begun_again)


func test_a_player_gone_is_forgotten() -> void:
	var traffic: VoiceTraffic = VoiceTraffic.new()
	for index in VoiceRules.PACKETS_A_SECOND:
		traffic.allow("ash", 5.0)
	assert_bool(traffic.allow("ash", 5.0)).is_false()
	traffic.forget("ash")
	assert_bool(traffic.allow("ash", 5.0)).is_true()
