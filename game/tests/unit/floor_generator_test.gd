extends GdUnitTestSuite
## Guards floor generation, including the Phase 3 acceptance criterion that one
## hundred generated seeds pass connectivity and extraction reachability.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"
const SEED_COUNT: int = 100


func _config() -> FloorConfig:
	return load(CONFIG_PATH).duplicate(true) as FloorConfig


func _generate(seed_value: int, config: FloorConfig = null) -> FloorGenerator.Result:
	var used: FloorConfig = config if config != null else _config()
	return FloorGenerator.generate(used, DeterministicRng.new(seed_value), 1)


# --- Acceptance: one hundred seeds ----------------------------------------


func test_one_hundred_seeds_all_generate_a_valid_floor() -> void:
	var config: FloorConfig = _config()
	var failures: PackedStringArray = PackedStringArray()

	for seed_value in range(1, SEED_COUNT + 1):
		var result: FloorGenerator.Result = _generate(seed_value, config)
		if not result.is_ok():
			failures.append("seed %d: %s" % [seed_value, ", ".join(result.problems)])
			continue
		# Validated again here, so a generator that accepted a bad plan cannot
		# hide behind its own approval.
		var problems: PackedStringArray = FloorValidator.validate(result.plan, config)
		if not problems.is_empty():
			failures.append("seed %d: %s" % [seed_value, ", ".join(problems)])

	(
		assert_array(failures)
		. override_failure_message(
			(
				"%d of %d seeds produced an invalid floor:\n%s"
				% [failures.size(), SEED_COUNT, "\n".join(failures)]
			)
		)
		. is_empty()
	)


func test_one_hundred_seeds_are_all_connected_and_can_extract() -> void:
	var config: FloorConfig = _config()
	for seed_value in range(1, SEED_COUNT + 1):
		var plan: FloorPlan = _generate(seed_value, config).plan
		assert_object(plan).override_failure_message("seed %d failed" % seed_value).is_not_null()

		var reachable: PackedInt32Array = plan.reachable_rooms(plan.entrance_index)
		(
			assert_int(reachable.size())
			. override_failure_message(
				(
					"seed %d: only %d of %d rooms reachable"
					% [seed_value, reachable.size(), plan.rooms.size()]
				)
			)
			. is_equal(plan.rooms.size())
		)

		var route: int = plan.route_length(plan.entrance_index, plan.extraction_index)
		(
			assert_int(route)
			. override_failure_message("seed %d: extraction unreachable" % seed_value)
			. is_greater_equal(config.min_route_length)
		)


func test_a_lock_never_seals_off_extraction() -> void:
	# The rule that makes a locked route a choice rather than a dead run.
	var config: FloorConfig = _config()
	for seed_value in range(1, SEED_COUNT + 1):
		var plan: FloorPlan = _generate(seed_value, config).plan
		var without_key: int = plan.route_length(plan.entrance_index, plan.extraction_index, false)
		(
			assert_int(without_key)
			. override_failure_message("seed %d: a locked door is the only route out" % seed_value)
			. is_greater_equal(0)
		)


# --- Determinism -----------------------------------------------------------


func test_the_same_seed_produces_an_identical_floor() -> void:
	for seed_value in [1, 77, 4242]:
		var first: FloorPlan = _generate(seed_value).plan
		var second: FloorPlan = _generate(seed_value).plan

		assert_int(second.rooms.size()).is_equal(first.rooms.size())
		assert_int(second.doors.size()).is_equal(first.doors.size())
		assert_int(second.entrance_index).is_equal(first.entrance_index)
		assert_int(second.extraction_index).is_equal(first.extraction_index)
		assert_vector(second.extraction_position).is_equal(first.extraction_position)

		for index in first.rooms.size():
			assert_vector(second.rooms[index].cell).is_equal(first.rooms[index].cell)
			assert_int(second.rooms[index].door_mask).is_equal(first.rooms[index].door_mask)
			assert_str(str(second.rooms[index].definition.id)).is_equal(
				str(first.rooms[index].definition.id)
			)


func test_different_seeds_produce_different_floors() -> void:
	var shapes: Dictionary = {}
	for seed_value in range(1, 31):
		var plan: FloorPlan = _generate(seed_value).plan
		var cells: PackedStringArray = PackedStringArray()
		for room in plan.rooms:
			cells.append(str(room.cell))
		shapes[",".join(cells)] = true

	# Some collisions are acceptable, thirty identical floors are not.
	assert_int(shapes.size()).is_greater(20)


func test_contents_do_not_disturb_the_layout() -> void:
	# Named streams exist so arming traps cannot shift where rooms are. Changing
	# the trap count must leave the floor shape untouched.
	var sparse: FloorConfig = _config()
	sparse.trap_count = 0
	var dense: FloorConfig = _config()
	dense.trap_count = 6

	var quiet: FloorPlan = _generate(909, sparse).plan
	var trapped: FloorPlan = _generate(909, dense).plan

	assert_int(trapped.rooms.size()).is_equal(quiet.rooms.size())
	for index in quiet.rooms.size():
		assert_vector(trapped.rooms[index].cell).is_equal(quiet.rooms[index].cell)
		assert_int(trapped.rooms[index].door_mask).is_equal(quiet.rooms[index].door_mask)
	assert_int(trapped.trap_count()).is_greater(quiet.trap_count())


# --- Shape and contents ----------------------------------------------------


func test_the_floor_has_the_requested_number_of_rooms() -> void:
	var config: FloorConfig = _config()
	var plan: FloorPlan = _generate(12, config).plan
	assert_int(plan.rooms.size()).is_equal(config.room_count)


func test_every_cell_is_occupied_once() -> void:
	var plan: FloorPlan = _generate(31, _config()).plan
	var cells: Dictionary = {}
	for room in plan.rooms:
		assert_bool(cells.has(room.cell)).is_false()
		cells[room.cell] = true


func test_endpoints_use_their_dedicated_templates() -> void:
	for seed_value in [2, 19, 500]:
		var plan: FloorPlan = _generate(seed_value).plan
		assert_int(plan.rooms[plan.entrance_index].definition.purpose).is_equal(
			RoomDefinition.Purpose.ENTRANCE
		)
		assert_int(plan.rooms[plan.extraction_index].definition.purpose).is_equal(
			RoomDefinition.Purpose.EXTRACTION
		)


func test_every_room_template_accepts_the_doors_it_received() -> void:
	for seed_value in range(1, 26):
		var plan: FloorPlan = _generate(seed_value).plan
		for index in plan.rooms.size():
			var room: FloorPlan.PlacedRoom = plan.rooms[index]
			(
				assert_bool(room.definition.accepts(room.door_mask))
				. override_failure_message(
					(
						"seed %d room %d: %s rejects %s"
						% [
							seed_value,
							index,
							room.definition.id,
							RoomSide.to_string_mask(room.door_mask)
						]
					)
				)
				. is_true()
			)


func test_traps_are_armed_but_never_at_the_entrance() -> void:
	for seed_value in range(1, 26):
		var plan: FloorPlan = _generate(seed_value).plan
		assert_int(plan.trap_count()).is_greater(0)
		assert_int(plan.rooms[plan.entrance_index].traps.size()).is_equal(0)


func test_the_key_is_reachable_without_its_own_door() -> void:
	for seed_value in range(1, 26):
		var plan: FloorPlan = _generate(seed_value).plan
		if plan.key_room_index == -1:
			continue
		var open_side: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
		(
			assert_bool(open_side.has(plan.key_room_index))
			. override_failure_message("seed %d: the key is behind the door it opens" % seed_value)
			. is_true()
		)


func test_most_of_the_floor_is_left_unlit() -> void:
	# An already lit floor would undo the darkness rule outright.
	var config: FloorConfig = _config()
	for seed_value in [3, 44, 812]:
		var plan: FloorPlan = _generate(seed_value, config).plan
		var lights: int = 0
		for room in plan.rooms:
			lights += room.lights.size()
		assert_int(lights).is_less_equal(config.lit_point_count)
		assert_int(lights).is_less(plan.rooms.size())


# --- Failure handling ------------------------------------------------------


func test_an_unsatisfiable_route_length_fails_loudly() -> void:
	var config: FloorConfig = _config()
	config.room_count = 6
	config.min_route_length = 5
	config.branch_chance = 0.9

	var result: FloorGenerator.Result = _generate(5, config)
	# Either it genuinely found a long enough route, or it reported why not.
	# What it must never do is return a floor that breaks its own contract.
	if result.is_ok():
		(
			assert_int(
				result.plan.route_length(result.plan.entrance_index, result.plan.extraction_index)
			)
			. is_greater_equal(config.min_route_length)
		)
	else:
		assert_array(result.problems).is_not_empty()


func test_a_config_with_no_templates_is_rejected_before_generating() -> void:
	var config: FloorConfig = FloorConfig.new()
	var result: FloorGenerator.Result = _generate(1, config)

	assert_bool(result.is_ok()).is_false()
	assert_int(result.attempts).is_equal(0)
	assert_array(result.problems).is_not_empty()


func test_the_shipped_catacombs_config_is_sound() -> void:
	assert_array(_config().describe_problems()).is_empty()
