extends GdUnitTestSuite
## Where an instance's parties come in (decision 0054): six entrances far apart on the room graph,
## none of them the way out, the stairs or behind a lock, and each party at the free one farthest
## from those already inside.


func _plan(seed_value: int) -> FloorPlan:
	var config: FloorConfig = BiomeLadder.load_default().config_for(1)
	var result: FloorGenerator.Result = FloorGenerator.generate(
		config, DeterministicRng.new(seed_value).derive("dungeon"), 1, seed_value
	)
	assert_bool(result.is_ok()).is_true()
	return result.plan


func test_six_entrances_the_floors_own_first_and_none_where_it_must_not_be() -> void:
	for seed_value: int in [4242, 7, 99999]:
		var plan: FloorPlan = _plan(seed_value)
		var entrances: PackedInt32Array = EntrancePicker.pick(plan, 6)
		assert_int(entrances.size()).is_equal(6)
		assert_int(entrances[0]).is_equal(plan.entrance_index)
		var open: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
		var seen: Dictionary = {}
		for room in entrances:
			assert_bool(seen.has(room)).is_false()
			seen[room] = true
			assert_int(room).is_not_equal(plan.extraction_index)
			assert_int(room).is_not_equal(plan.descent_index)
			assert_bool(open.has(room)).override_failure_message("behind a lock").is_true()


func test_entrances_are_far_apart_far_more_than_rooms_chosen_at_random_would_be() -> void:
	var plan: FloorPlan = _plan(4242)
	var entrances: PackedInt32Array = EntrancePicker.pick(plan, 6)
	var closest: int = 9999
	for a in entrances.size():
		var from_a: Dictionary = EntrancePicker.distances_from(plan, entrances[a])
		for b in range(a + 1, entrances.size()):
			closest = mini(closest, int(from_a[entrances[b]]))
	# Forty-eight rooms: six spread across them sit several doors from one another.
	assert_int(closest).is_greater_equal(3)


func test_the_same_floor_always_has_the_same_entrances() -> void:
	var first: PackedInt32Array = EntrancePicker.pick(_plan(4242), 6)
	var second: PackedInt32Array = EntrancePicker.pick(_plan(4242), 6)
	assert_array(Array(first)).is_equal(Array(second))


func test_each_party_comes_in_at_the_free_entrance_farthest_from_those_inside() -> void:
	var plan: FloorPlan = _plan(4242)
	var entrances: PackedInt32Array = EntrancePicker.pick(plan, 6)
	assert_int(EntrancePicker.farthest_free(plan, entrances, [])).is_equal(0)
	var taken: Array[int] = [0]
	var second: int = EntrancePicker.farthest_free(plan, entrances, taken)
	assert_int(second).is_not_equal(0)
	# No other free entrance is farther from the first than the one chosen.
	var from_first: Dictionary = EntrancePicker.distances_from(plan, entrances[0])
	for place in entrances.size():
		if place != 0:
			assert_int(int(from_first[entrances[place]])).is_less_equal(
				int(from_first[entrances[second]])
			)
	for i in 5:
		var next: int = EntrancePicker.farthest_free(plan, entrances, taken)
		if next == -1:
			break
		assert_bool(taken.has(next)).is_false()
		taken.append(next)
	assert_int(taken.size()).is_equal(6)
	assert_int(EntrancePicker.farthest_free(plan, entrances, taken)).is_equal(-1)
	assert_int(EntrancePicker.positions(plan, entrances).size()).is_equal(6)
