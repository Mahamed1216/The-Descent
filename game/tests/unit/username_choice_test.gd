extends GdUnitTestSuite
## Choosing a username from the game's side (decision 0052), driven by answers given here rather
## than a server's: the plain mistakes caught as the player types, nothing sent that cannot be a
## name, and every refusal the server gives said in words.


func _typing(existing: String = "") -> UsernameChoice:
	var choice: UsernameChoice = UsernameChoice.new()
	choice.begin(existing)
	return choice


func _type(choice: UsernameChoice, letters: String) -> void:
	for letter in letters:
		choice.type_letter(letter)


func test_a_name_starts_with_a_letter_then_takes_letters_digits_and_underscores() -> void:
	var choice: UsernameChoice = _typing()
	_type(choice, "9_Grave digger-99!")
	assert_str(choice.typed).is_equal("Gravedigger99")
	choice.erase()
	assert_str(choice.typed).is_equal("Gravedigger9")
	_type(choice, "_é")
	assert_str(choice.typed).is_equal("Gravedigger9_")


func test_a_name_stops_at_sixteen_letters() -> void:
	var choice: UsernameChoice = _typing()
	_type(choice, "A".repeat(20))
	assert_int(choice.typed.length()).is_equal(UsernameChoice.MOST)


func test_nothing_is_typed_unless_a_name_is_being_chosen() -> void:
	var choice: UsernameChoice = UsernameChoice.new()
	_type(choice, "Ash")
	assert_str(choice.typed).is_empty()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.IDLE)


func test_a_name_too_short_or_already_the_accounts_is_never_sent() -> void:
	var choice: UsernameChoice = _typing("Wanderer")
	_type(choice, "As")
	assert_str(choice.problem()).contains("at least 3")
	assert_bool(await choice.save()).is_false()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.TYPING)
	assert_str(choice.words).contains("at least 3")

	choice.begin("Wanderer")
	_type(choice, "Wanderer")
	assert_bool(await choice.save()).is_false()
	assert_str(choice.words).is_equal("That is already your name.")


func test_a_saved_name_becomes_the_accounts() -> void:
	var choice: UsernameChoice = _typing()
	_type(choice, "Wanderer")
	assert_bool(choice.take_saved(200, {"username": "Wanderer"})).is_true()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.DONE)
	assert_str(choice.current).is_equal("Wanderer")
	assert_str(choice.words).contains("see you as Wanderer")


func test_every_refusal_is_said_in_words_and_the_player_can_try_again() -> void:
	for code: String in [
		"bad_shape", "reserved", "offensive", "looks_like_address", "taken", "recently_used"
	]:
		var choice: UsernameChoice = _typing()
		_type(choice, "Wanderer")
		var status: int = 409 if code in ["taken", "recently_used"] else 400
		assert_bool(choice.take_saved(status, {"error": code})).is_false()
		assert_int(choice.stage).is_equal(UsernameChoice.Stage.TYPING)
		assert_str(choice.words).is_equal(str(UsernameChoice.WORDS[code]))
		assert_str(choice.typed).is_equal("Wanderer")


func test_a_change_too_soon_says_when_the_next_is_open() -> void:
	var choice: UsernameChoice = _typing("Wanderer")
	_type(choice, "Gravekeeper")
	choice.take_saved(409, {"error": "too_soon", "until": "2026-11-06T14:08:31.018Z"})
	assert_str(choice.words).starts_with(str(UsernameChoice.WORDS["too_soon"]))
	assert_str(choice.words).contains("2026-11-06")
	assert_str(choice.current).is_equal("Wanderer")


func test_no_answer_and_an_unknown_answer_each_say_something() -> void:
	var choice: UsernameChoice = _typing()
	_type(choice, "Wanderer")
	choice.take_saved(0, {})
	assert_str(choice.words).is_equal(str(UsernameChoice.WORDS["unreachable"]))
	choice.take_saved(500, {"error": "internal"})
	assert_str(choice.words).is_not_empty()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.TYPING)


func test_backing_out_sends_nothing_but_not_while_saving() -> void:
	var choice: UsernameChoice = _typing()
	_type(choice, "Wanderer")
	choice.back_out()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.IDLE)

	choice.begin("")
	choice.stage = UsernameChoice.Stage.SAVING
	choice.back_out()
	assert_int(choice.stage).is_equal(UsernameChoice.Stage.SAVING)


func test_it_says_whenever_anything_shown_changes() -> void:
	var choice: UsernameChoice = UsernameChoice.new()
	var told: Array[int] = [0]
	choice.changed.connect(func() -> void: told[0] += 1)
	choice.begin("")
	choice.type_letter("A")
	choice.erase()
	choice.take_saved(409, {"error": "taken"})
	choice.back_out()
	assert_int(told[0]).is_equal(5)
