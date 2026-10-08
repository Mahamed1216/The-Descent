extends GdUnitTestSuite
## Talking, as a player's machine shows it (decision 0057): each line named only when the server
## named it, the milder words hidden if the player chose, a line for the party sent as one, a line
## nobody saw offered only to mute or report, and a player right-clicked offered to be unmuted once
## muted.

var _chat: ChatBox
var _strong_before: bool = true


func before_test() -> void:
	_strong_before = Settings.data.chat_strong_filter
	_chat = auto_free(ChatBox.new())
	add_child(_chat)
	_chat.size = Vector2(960.0, 540.0)


func after_test() -> void:
	Settings.data.chat_strong_filter = _strong_before


func test_a_line_is_named_only_when_the_server_named_it() -> void:
	_chat.hear({"id": 1, "text": "over here", "ch": "near", "name": "Birch", "rs": 1, "ps": 0})
	_chat.hear({"id": 2, "text": "who is there", "ch": "near"})
	_chat.hear({"id": 3, "text": "regroup", "ch": "party", "name": "Cedar"})
	assert_str(_rows(0)).is_equal("Birch: over here")
	assert_bool(_chat.lines[0]["named"]).is_true()
	assert_str(_rows(1)).is_equal("(unseen): who is there")
	assert_bool(_chat.lines[1]["named"]).is_false()
	assert_str(_rows(2)).is_equal("[party] Cedar: regroup")


func test_the_milder_words_are_hidden_only_if_the_player_chose_it() -> void:
	_chat.take_words(["grue"], ["hell"])
	Settings.data.chat_strong_filter = true
	assert_str(_chat.hear({"id": 1, "text": "what the hell", "ch": "near"})).is_equal(
		"what the ****"
	)
	Settings.data.chat_strong_filter = false
	assert_str(_chat.hear({"id": 2, "text": "what the hell", "ch": "near"})).is_equal(
		"what the hell"
	)


func test_a_long_word_is_broken_across_rows_rather_than_overhanging() -> void:
	var rows: PackedStringArray = ChatBox.wrap_line("x".repeat(120), 120)
	for row in rows:
		assert_int(PixelText.width_of(row)).is_less_equal(120)
	assert_str("".join(rows)).is_equal("x".repeat(120))


func test_a_line_begun_with_slash_p_goes_to_the_party() -> void:
	var said: Array = []
	_chat.spoke.connect(func(text: String, party: bool) -> void: said.append([text, party]))
	_chat.open()
	for letter in "/p hold the door":
		_type(letter)
	_press(KEY_ENTER)
	_chat.open()
	for letter in "hello":
		_type(letter)
	_press(KEY_ENTER)
	assert_array(said).is_equal([["hold the door", true], ["hello", false]])
	assert_bool(_chat.is_open()).is_false()


func test_escape_gives_up_the_line_and_nothing_is_said() -> void:
	var said: Array = []
	_chat.spoke.connect(func(text: String, party: bool) -> void: said.append([text, party]))
	_chat.open()
	_type("x")
	_press(KEY_ESCAPE)
	assert_array(said).is_empty()
	assert_bool(_chat.is_open()).is_false()


func test_a_line_nobody_saw_is_offered_only_to_mute_or_report() -> void:
	_chat.hear({"id": 1, "text": "hi", "ch": "near", "name": "Birch"})
	_chat.hear({"id": 2, "text": "hi", "ch": "near"})
	assert_array(_chat.choices_for(0)).is_equal(["mute", "block", "report"])
	assert_array(_chat.choices_for(1)).is_equal(["mute", "report"])


func test_a_player_muted_from_the_menu_is_offered_to_be_unmuted() -> void:
	var menu: PlayerMenu = auto_free(PlayerMenu.new())
	assert_str(menu.action_of(1, 7)).is_equal("mute")
	menu.muted[7] = true
	assert_str(menu.action_of(1, 7)).is_equal("unmute")
	assert_str(menu.action_of(0, 7)).is_equal("invite")
	assert_str(menu.action_of(2, 7)).is_equal("block")


func _rows(index: int) -> String:
	return " ".join(_chat.lines[index]["rows"])


func _type(letter: String) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	key.unicode = letter.unicode_at(0)
	_chat.call(&"_input", key)


func _press(code: Key) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.pressed = true
	key.keycode = code
	_chat.call(&"_input", key)
