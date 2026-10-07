extends GdUnitTestSuite
## Who an instance takes in and holds (decision 0054): new parties only in the window and only
## six; each party at its own entrance, far from the rest; a dropped player held ninety seconds;
## and the instance over once its window is shut and nobody is in it.


func _roster() -> InstanceRoster:
	var config: FloorConfig = BiomeLadder.load_default().config_for(1)
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, DeterministicRng.new(4242).derive("dungeon"), 1, 4242
	)
	var roster: InstanceRoster = InstanceRoster.new(
		result.plan, EntrancePicker.pick(result.plan, 6), 1000.0
	)
	roster.window_seconds = 240.0
	return roster


func test_new_parties_only_while_the_window_is_open_and_only_six() -> void:
	var roster: InstanceRoster = _roster()
	for index in 6:
		assert_str(roster.refusal("acct-%d" % index, "party-%d" % index, 1010.0)).is_empty()
		roster.arrive("party-%d" % index)
	assert_str(roster.refusal("acct-7", "party-7", 1010.0)).is_equal(InstanceRoster.FULL)
	# A party already inside may still bring its own, even once the window has shut.
	assert_str(roster.refusal("acct-8", "party-2", 1300.0)).is_empty()
	var late: InstanceRoster = _roster()
	assert_str(late.refusal("acct-1", "party-1", 1241.0)).is_equal(InstanceRoster.CLOSED)


func test_each_party_has_an_entrance_of_its_own_and_its_members_share_it() -> void:
	var roster: InstanceRoster = _roster()
	var first: Vector2i = roster.arrive("party-a")
	var second: Vector2i = roster.arrive("party-b")
	var mate: Vector2i = roster.arrive("party-a")
	assert_int(first.x).is_equal(0)
	assert_int(second.x).is_not_equal(first.x)
	assert_vector(mate).is_equal(Vector2i(first.x, 1))


func test_a_dropped_player_is_held_ninety_seconds_and_may_come_back_after_the_window() -> void:
	var roster: InstanceRoster = _roster()
	roster.arrive("party-a")
	roster.hold("acct-a", "party-a", {"x": 12.0}, 1200.0)
	assert_bool(roster.is_held("acct-a")).is_true()
	# Back after the window has shut: still let in, to the delver held for them.
	assert_str(roster.refusal("acct-a", "solo-other", 1250.0)).is_empty()
	assert_array(roster.expired(1289.0)).is_empty()
	assert_dict(roster.take_back("acct-a")).is_equal({"x": 12.0})
	assert_bool(roster.is_held("acct-a")).is_false()

	roster.hold("acct-a", "party-a", {}, 1300.0)
	assert_array(roster.expired(1390.0)).is_equal(["acct-a"])
	assert_bool(roster.is_held("acct-a")).is_false()


func test_the_instance_is_over_once_its_window_is_shut_and_nobody_is_in_or_held() -> void:
	var roster: InstanceRoster = _roster()
	assert_bool(roster.is_over(1100.0, 0)).is_false()
	assert_bool(roster.is_over(1300.0, 1)).is_false()
	roster.hold("acct-a", "party-a", {}, 1290.0)
	assert_bool(roster.is_over(1300.0, 0)).is_false()
	roster.release("acct-a")
	assert_bool(roster.is_over(1300.0, 0)).is_true()
