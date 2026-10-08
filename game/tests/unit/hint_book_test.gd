extends GdUnitTestSuite
## The first lessons (decision 0060): each told once, in turn, for as long as it matters and long
## enough to read, and remembered.


func _keys(action: StringName) -> String:
	return {&"torch_toggle": "F", &"interact": "E", &"attack": "Left mouse"}.get(action, "K")


func test_a_hint_offered_is_shown_on_the_next_tick_and_told() -> void:
	var book: HintBook = HintBook.new()
	var told: Array[StringName] = []
	book.told.connect(func(id: StringName) -> void: told.append(id))
	assert_bool(book.offer(HintBook.TORCH)).is_true()
	# Offered is not told: nothing has reached the screen yet.
	assert_str(String(book.showing())).is_empty()
	assert_bool(book.is_told(HintBook.TORCH)).is_false()

	book.tick(0.016)
	assert_str(String(book.showing())).is_equal(String(HintBook.TORCH))
	assert_bool(book.is_told(HintBook.TORCH)).is_true()
	assert_array(told).contains_exactly([HintBook.TORCH])


func test_a_hint_told_is_never_offered_again() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.DOORS)
	book.tick(0.016)
	book.tick(HintBook.SHOWN_FOR + 1.0)
	assert_str(String(book.showing())).is_empty()
	assert_bool(book.offer(HintBook.DOORS)).is_false()
	book.tick(0.016)
	assert_str(String(book.showing())).is_empty()


func test_hints_told_before_are_not_told_again() -> void:
	var book: HintBook = HintBook.new([HintBook.TORCH, HintBook.GATE])
	assert_bool(book.offer(HintBook.TORCH)).is_false()
	assert_bool(book.offer(HintBook.GATE)).is_false()
	assert_bool(book.offer(HintBook.STAIRS)).is_true()


func test_with_hints_off_nothing_is_told() -> void:
	var book: HintBook = HintBook.new([], false)
	assert_bool(book.offer(HintBook.TORCH)).is_false()
	book.tick(0.016)
	assert_str(String(book.showing())).is_empty()


func test_an_unknown_hint_is_refused() -> void:
	var book: HintBook = HintBook.new()
	assert_bool(book.offer(&"secret_door_ahead")).is_false()


func test_a_hint_stays_ten_seconds_when_nothing_is_done() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.STAIRS)
	book.tick(0.016)
	book.tick(HintBook.SHOWN_FOR - 0.5)
	assert_str(String(book.showing())).is_equal(String(HintBook.STAIRS))
	book.tick(0.6)
	assert_str(String(book.showing())).is_empty()


func test_a_hint_done_at_once_still_stays_long_enough_to_read() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.DOORS)
	book.tick(0.016)
	book.done(HintBook.DOORS)
	book.tick(HintBook.AT_LEAST - 0.2)
	assert_str(String(book.showing())).is_equal(String(HintBook.DOORS))
	book.tick(0.3)
	assert_str(String(book.showing())).is_empty()


func test_a_hint_done_late_goes_soon_after() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.PACK)
	book.tick(0.016)
	book.tick(6.0)
	book.done(HintBook.PACK)
	book.tick(HintBook.FADE_OUT + 0.05)
	assert_str(String(book.showing())).is_empty()


func test_hints_wait_their_turn_in_the_order_offered() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.TORCH)
	book.offer(HintBook.CREATURE)
	book.offer(HintBook.DOORS)
	# Offered twice, waiting once.
	book.offer(HintBook.CREATURE)
	book.tick(0.016)
	assert_str(String(book.showing())).is_equal(String(HintBook.TORCH))
	assert_array(book.waiting()).contains_exactly([HintBook.CREATURE, HintBook.DOORS])
	book.tick(HintBook.SHOWN_FOR)
	assert_str(String(book.showing())).is_equal(String(HintBook.CREATURE))
	book.tick(HintBook.SHOWN_FOR)
	assert_str(String(book.showing())).is_equal(String(HintBook.DOORS))


func test_a_hint_done_before_its_turn_is_shown_only_long_enough_to_read() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.TORCH)
	book.offer(HintBook.SEARCH)
	book.tick(0.016)
	book.done(HintBook.SEARCH)
	book.tick(HintBook.SHOWN_FOR)
	assert_str(String(book.showing())).is_equal(String(HintBook.SEARCH))
	book.tick(HintBook.AT_LEAST + 0.05)
	assert_str(String(book.showing())).is_empty()


func test_a_death_is_told_at_once_over_the_hint_showing() -> void:
	var book: HintBook = HintBook.new()
	book.offer(HintBook.DRAUGHT)
	book.tick(0.016)
	assert_bool(book.offer(HintBook.DEATH, true)).is_true()
	book.tick(0.016)
	assert_str(String(book.showing())).is_equal(String(HintBook.DEATH))
	# The draught was shown, so it was told.
	assert_bool(book.is_told(HintBook.DRAUGHT)).is_true()


func test_a_hint_comes_in_and_goes_softly() -> void:
	var book: HintBook = HintBook.new()
	assert_float(book.opacity()).is_equal(0.0)
	book.offer(HintBook.GATE)
	book.tick(0.016)
	assert_float(book.opacity()).is_less(1.0)
	book.tick(HintBook.FADE_IN)
	assert_float(book.opacity()).is_equal(1.0)
	book.tick(HintBook.SHOWN_FOR - HintBook.FADE_IN - HintBook.FADE_OUT * 0.5 - 0.016)
	assert_float(book.opacity()).is_equal_approx(0.5, 0.05)


func test_the_words_name_each_action_by_the_key_it_is_on() -> void:
	var lines: PackedStringArray = HintBook.words(HintBook.TORCH, _keys)
	assert_str(lines[0]).contains("[F] lights or douses it")
	assert_str(lines[0]).not_contains("{")
	var creature: PackedStringArray = HintBook.words(HintBook.CREATURE, _keys)
	assert_str(creature[0]).contains("[Left mouse] strikes")


func test_an_action_on_no_key_is_written_as_a_question() -> void:
	var lines: PackedStringArray = HintBook.words(
		HintBook.DOORS, func(_action: StringName) -> String: return ""
	)
	assert_str(lines[0]).starts_with("[?] opens")


func test_every_hint_has_words_that_fit_the_screen() -> void:
	# A long key name, as a player might bind, still leaves every line inside the screen.
	for id in HintBook.ALL:
		var lines: PackedStringArray = HintBook.words(
			id, func(_action: StringName) -> String: return "Right mouse"
		)
		assert_int(lines.size()).is_between(1, 2)
		for line in lines:
			assert_int(PixelText.width_of(line)).is_less_equal(900)
