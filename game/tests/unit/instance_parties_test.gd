extends GdUnitTestSuite
## Parties in an instance (decision 0056): everybody with the party they came with or alone; two
## who meet may make a party by an invitation answered within thirty seconds; three at most;
## leaving at any time.


func _parties() -> InstanceParties:
	var parties: InstanceParties = InstanceParties.new()
	parties.join("ash", "")
	parties.join("birch", "")
	parties.join("cedar", "queued")
	parties.join("dusk", "queued")
	return parties


func test_everybody_comes_in_with_their_party_or_alone() -> void:
	var parties: InstanceParties = _parties()
	assert_str(parties.party_of("ash")).is_equal("ash")
	assert_array(parties.members("queued")).contains_exactly_in_any_order(["cedar", "dusk"])
	assert_bool(parties.is_in_a_party("ash")).is_false()
	assert_bool(parties.is_in_a_party("cedar")).is_true()


func test_an_invitation_accepted_in_time_makes_a_party() -> void:
	var parties: InstanceParties = _parties()
	var number: Variant = parties.invite("ash", "birch", 10.0)
	assert_int(number as int).is_greater(0)
	assert_str(parties.inviter_of(number as int)).is_equal("ash")
	var answered: Dictionary = parties.answer(number as int, "birch", true, 20.0)
	assert_str(str(answered["left"])).is_equal("birch")
	assert_str(parties.party_of("birch")).is_equal(parties.party_of("ash"))


func test_an_invitation_answered_late_or_by_another_is_gone() -> void:
	var parties: InstanceParties = _parties()
	var late: int = parties.invite("ash", "birch", 10.0) as int
	assert_str(str(parties.answer(late, "birch", true, 41.0)["refusal"])).is_equal(
		InstanceParties.GONE
	)
	var stolen: int = parties.invite("ash", "birch", 50.0) as int
	assert_str(str(parties.answer(stolen, "cedar", true, 51.0)["refusal"])).is_equal(
		InstanceParties.GONE
	)
	assert_str(parties.party_of("birch")).is_equal("birch")


func test_a_party_is_three_at_most_and_nobody_is_invited_twice_at_once() -> void:
	var parties: InstanceParties = _parties()
	parties.join("elm", "")
	var number: int = parties.invite("cedar", "ash", 1.0) as int
	assert_str(str(parties.invite("cedar", "ash", 2.0))).is_equal(InstanceParties.INVITED)
	parties.answer(number, "ash", true, 3.0)
	assert_str(str(parties.invite("cedar", "elm", 4.0))).is_equal(InstanceParties.FULL)
	assert_str(str(parties.invite("cedar", "dusk", 4.0))).is_equal(InstanceParties.TOGETHER)


func test_leaving_makes_a_party_of_your_own_and_parts_a_party_begun_for_you() -> void:
	var parties: InstanceParties = _parties()
	var number: int = parties.invite("ash", "birch", 1.0) as int
	parties.answer(number, "birch", true, 2.0)
	# The party is named for Ash, who came alone: Ash leaving must still part them.
	assert_str(parties.leave("ash")).is_equal("ash")
	assert_str(parties.party_of("ash")).is_not_equal(parties.party_of("birch"))
	assert_bool(parties.is_in_a_party("birch")).is_false()
	# Alone already, there is nothing to leave.
	assert_str(parties.leave("ash")).is_empty()
