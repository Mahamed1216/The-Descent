extends GdUnitTestSuite
## Being held in a web: slowed for a while, then free; a second web holds no worse than the
## worst of the two; and a body webs cannot hold is not held at all.


func test_a_web_holds_for_its_time_and_then_gives() -> void:
	var snare: Snare = Snare.new()
	assert_bool(snare.catch(2.0, 0.25)).is_true()
	assert_bool(snare.is_held()).is_true()
	assert_float(snare.speed_multiplier()).is_equal(0.25)
	snare.tick(1.5)
	assert_bool(snare.is_held()).is_true()
	snare.tick(0.6)
	assert_bool(snare.is_held()).is_false()
	assert_float(snare.speed_multiplier()).is_equal(1.0)


func test_a_second_web_holds_as_long_and_as_tight_as_the_worse_of_the_two() -> void:
	var snare: Snare = Snare.new()
	snare.catch(1.0, 0.5)
	snare.catch(3.0, 0.3)
	assert_float(snare.get_left()).is_equal(3.0)
	assert_float(snare.speed_multiplier()).is_equal(0.3)
	snare.catch(0.5, 0.8)
	assert_float(snare.get_left()).is_equal(3.0)
	assert_float(snare.speed_multiplier()).is_equal(0.3)


func test_a_body_webs_cannot_hold_is_not_held() -> void:
	var snare: Snare = Snare.new()
	snare.hold = 0.0
	assert_bool(snare.catch(2.0, 0.25)).is_false()
	assert_bool(snare.is_held()).is_false()


func test_a_body_webs_hold_less_is_held_for_less() -> void:
	var snare: Snare = Snare.new()
	snare.hold = 0.5
	snare.catch(2.0, 0.25)
	assert_float(snare.get_left()).is_equal(1.0)


func test_clearing_frees_at_once() -> void:
	var snare: Snare = Snare.new()
	snare.catch(2.0, 0.25)
	snare.clear()
	assert_bool(snare.is_held()).is_false()
	assert_float(snare.speed_multiplier()).is_equal(1.0)
