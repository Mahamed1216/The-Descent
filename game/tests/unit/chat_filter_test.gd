extends GdUnitTestSuite
## Hiding words in what players say (decision 0057): letter for letter, as stars, however the word
## is written round the filter, and never a word innocent inside a longer one, nor a number. The
## words are made up here, standing for the lists the service keeps.


func _filter() -> ChatFilter:
	return ChatFilter.new(["grue", "blort"], ["hell", "ass"])


func test_a_word_is_hidden_anywhere_letter_for_letter_and_the_rest_kept() -> void:
	var filter: ChatFilter = _filter()
	assert_str(filter.clean("a grue here")).is_equal("a **** here")
	assert_str(filter.clean("GRUE!")).is_equal("****!")
	assert_str(filter.clean("blorts and grues")).is_equal("*****s and ****s")
	assert_str(filter.clean("nothing to hide")).is_equal("nothing to hide")


func test_a_word_written_round_the_filter_is_hidden_all_the_same() -> void:
	var filter: ChatFilter = _filter()
	# Digits for letters, marks inside, letters spaced out, and a Cyrillic e drawn like ours.
	assert_str(filter.clean("9ru3")).is_equal("****")
	assert_str(filter.clean("g.r.u.e")).is_equal("*.*.*.*")
	assert_str(filter.clean("g r u e")).is_equal("* * * *")
	assert_str(filter.clean("gru" + char(0x0435))).is_equal("****")
	assert_str(filter.clean("gr_ue")).is_equal("**_**")


func test_a_whole_word_is_hidden_only_whole_or_with_an_ending() -> void:
	var filter: ChatFilter = _filter()
	assert_str(filter.clean("what the hell")).is_equal("what the ****")
	assert_str(filter.clean("hells, helled!")).is_equal("*****, ******!")
	assert_str(filter.clean("hello shell class pass")).is_equal("hello shell class pass")
	assert_str(filter.clean("h e l l")).is_equal("* * * *")


func test_a_number_is_never_hidden_though_its_digits_read_as_a_word() -> void:
	var filter: ChatFilter = _filter()
	assert_str(filter.clean("455 gold")).is_equal("455 gold")
	assert_str(filter.clean("a55")).is_equal("***")


func test_an_empty_filter_changes_nothing() -> void:
	assert_bool(ChatFilter.new().is_empty()).is_true()
	assert_str(ChatFilter.new().clean("Grue, Hell")).is_equal("Grue, Hell")


func test_every_look_alike_has_a_letter_it_reads_as() -> void:
	assert_int(ChatFilter.LOOK_ALIKES.length()).is_equal(ChatFilter.READ_AS.length())
	assert_str(ChatFilter.read_as_letters("B4D-W0RD")).is_equal("badword")
