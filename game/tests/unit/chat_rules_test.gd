extends GdUnitTestSuite
## What a line may be, and how far it carries (decision 0057): nothing in it that is not writing,
## a hundred and twenty letters at most, twelve tiles through open air, and through a wall or a
## shut door only from close by.


func test_a_line_is_tidied_of_whatever_is_not_writing() -> void:
	assert_str(ChatRules.tidy("  hello    there  ")).is_equal("hello there")
	assert_str(ChatRules.tidy("tab\there\nand there")).is_equal("tab here and there")
	# Control characters, a joiner, and a mark that turns the text round.
	var marks: String = "a" + char(1) + "b" + char(0x200B) + "c" + char(0x202E) + "d"
	assert_str(ChatRules.tidy(marks)).is_equal("abcd")
	assert_str(ChatRules.tidy("   ")).is_equal("")


func test_a_line_is_never_longer_than_a_hundred_and_twenty_letters() -> void:
	assert_int(ChatRules.tidy("x".repeat(500)).length()).is_equal(ChatRules.LINE_LENGTH)
	assert_int(ChatRules.tidy("word ".repeat(60)).length()).is_less_equal(ChatRules.LINE_LENGTH)


func test_a_line_carries_twelve_tiles_through_open_air() -> void:
	var open: PackedVector2Array = PackedVector2Array()
	assert_bool(ChatRules.carries(Vector2.ZERO, Vector2(380.0, 0.0), open)).is_true()
	assert_bool(ChatRules.carries(Vector2.ZERO, Vector2(390.0, 0.0), open)).is_false()


func test_a_wall_or_shut_door_between_lets_a_line_through_only_from_close_by() -> void:
	var wall: PackedVector2Array = PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, 200.0)])
	var through: float = ChatRules.RANGE - ChatRules.WALL_PENALTY
	assert_bool(ChatRules.carries(Vector2.ZERO, Vector2(through - 8.0, 0.0), wall)).is_true()
	assert_bool(ChatRules.carries(Vector2.ZERO, Vector2(through + 8.0, 0.0), wall)).is_false()
	# The same distance with nothing between carries.
	(
		assert_bool(
			ChatRules.carries(Vector2.ZERO, Vector2(through + 8.0, 0.0), PackedVector2Array())
		)
		. is_true()
	)


func test_a_line_carries_as_far_as_a_party_may_be_asked() -> void:
	assert_float(InstanceParties.SPEAKING_RANGE).is_equal(ChatRules.RANGE)
