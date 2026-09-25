extends GdUnitTestSuite
## The message line: how long a line stays, how many show, and repeats.


func test_a_message_shows_whole_then_fades_then_goes() -> void:
	var feed: MessageFeed = MessageFeed.new()
	feed.push("Locked. It needs a key.")
	assert_int(feed.size()).is_equal(1)
	assert_float(feed.opacity_at(0)).is_equal(1.0)

	feed.tick(MessageFeed.HOLD + MessageFeed.FADE * 0.5)
	assert_float(feed.opacity_at(0)).is_equal_approx(0.5, 0.01)

	feed.tick(MessageFeed.FADE)
	assert_bool(feed.is_empty()).is_true()


func test_being_told_the_same_thing_again_brings_it_back_rather_than_stacking() -> void:
	# Rattling a locked door five times should read "locked" once, freshly.
	var feed: MessageFeed = MessageFeed.new()
	feed.push("Locked. It needs a key.")
	feed.tick(MessageFeed.HOLD + 0.2)
	feed.push("Locked. It needs a key.")

	assert_int(feed.size()).is_equal(1)
	assert_float(feed.opacity_at(0)).is_equal(1.0)


func test_only_the_newest_few_are_shown() -> void:
	var feed: MessageFeed = MessageFeed.new()
	for index in MessageFeed.CAPACITY + 2:
		feed.push("line %d" % index)

	assert_int(feed.size()).is_equal(MessageFeed.CAPACITY)
	assert_str(feed.text_at(feed.size() - 1)).is_equal("line %d" % (MessageFeed.CAPACITY + 1))
	assert_str(feed.text_at(0)).is_equal("line 2")


func test_nothing_is_not_a_message() -> void:
	var feed: MessageFeed = MessageFeed.new()
	feed.push("")
	assert_bool(feed.is_empty()).is_true()
