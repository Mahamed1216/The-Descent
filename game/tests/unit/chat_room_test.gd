extends GdUnitTestSuite
## Who may hear whom in an instance, and what each was said (decision 0057): a line a second; a
## mute one way and for the instance; a block both ways; the last fifty lines said to each, for a
## report; and a report once each, five at most.


func test_nobody_speaks_more_than_a_line_a_second() -> void:
	var room: ChatRoom = ChatRoom.new()
	assert_str(room.speak("ash", 10.0)).is_empty()
	assert_str(room.speak("ash", 10.5)).is_equal(ChatRoom.TOO_FAST)
	# Another player is not held back by it.
	assert_str(room.speak("birch", 10.5)).is_empty()
	assert_str(room.speak("ash", 11.0)).is_empty()


func test_a_mute_is_one_way_and_can_be_lifted() -> void:
	var room: ChatRoom = ChatRoom.new()
	room.mute("ash", "birch", true)
	assert_bool(room.may_hear("ash", "birch")).is_false()
	assert_bool(room.may_hear("birch", "ash")).is_true()
	room.mute("ash", "birch", false)
	assert_bool(room.may_hear("ash", "birch")).is_true()


func test_a_block_keeps_both_from_hearing_the_other() -> void:
	var room: ChatRoom = ChatRoom.new()
	room.set_blocks("ash", ["cedar"])
	room.block("birch", "ash")
	for pair: Array in [["ash", "cedar"], ["cedar", "ash"], ["ash", "birch"], ["birch", "ash"]]:
		assert_bool(room.may_hear(pair[0], pair[1])).is_false()
		assert_bool(room.is_blocked_between(pair[0], pair[1])).is_true()
	assert_bool(room.may_hear("birch", "cedar")).is_true()
	# Nobody hears themselves through the room: their own line is echoed apart.
	assert_bool(room.may_hear("ash", "ash")).is_false()


func test_the_last_fifty_lines_said_to_each_are_kept_for_a_report() -> void:
	var room: ChatRoom = ChatRoom.new()
	for index in 60:
		var from: String = "birch" if index % 2 == 0 else "cedar"
		room.heard("ash", _line(room.next_line(), from, "line %d" % index))
	var from_birch: Array = room.lines_from("ash", "birch")
	assert_int(from_birch.size()).is_equal(25)
	assert_str(str(from_birch[-1]["text"])).is_equal("line 58")
	assert_array(from_birch[0].keys()).contains_exactly_in_any_order(["text", "at", "channel"])
	# The first lines are forgotten; a line kept is found by its number.
	assert_dict(room.line_heard("ash", 1)).is_empty()
	assert_str(str(room.line_heard("ash", 60)["from"])).is_equal("cedar")
	assert_array(room.lines_from("birch", "ash")).is_empty()


func test_a_report_is_made_once_each_and_five_at_most() -> void:
	var room: ChatRoom = ChatRoom.new()
	assert_bool(room.report("ash", "ash")).is_false()
	assert_bool(room.report("ash", "birch")).is_true()
	assert_bool(room.report("ash", "birch")).is_false()
	for other in ["c", "d", "e", "f"]:
		assert_bool(room.report("ash", other)).is_true()
	assert_bool(room.report("ash", "g")).is_false()
	assert_bool(room.report("birch", "ash")).is_true()


func test_a_player_gone_is_forgotten_but_their_blocks_and_lines_stand() -> void:
	var room: ChatRoom = ChatRoom.new()
	room.block("ash", "birch")
	room.mute("ash", "cedar", true)
	room.heard("ash", _line(room.next_line(), "birch", "hello"))
	room.heard("cedar", _line(room.next_line(), "ash", "hi"))
	room.speak("ash", 5.0)
	room.forget("ash")
	assert_bool(room.is_blocked_between("ash", "birch")).is_true()
	assert_bool(room.may_hear("ash", "cedar")).is_true()
	assert_array(room.lines_from("ash", "birch")).is_empty()
	assert_int(room.lines_from("cedar", "ash").size()).is_equal(1)
	assert_str(room.speak("ash", 5.1)).is_empty()


func _line(id: int, from: String, text: String) -> Dictionary:
	return {
		"id": id,
		"from": from,
		"name": from.capitalize(),
		"text": text,
		"at": float(id),
		"channel": "near",
		"named": true,
	}
