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


func test_every_key_is_reachable_without_opening_anything() -> void:
	# Not just the first key: locking a fifth door can strand the key to the
	# second, and a floor where one key of four cannot be reached is as dead as
	# a floor with no key at all.
	for seed_value in range(1, 26):
		var plan: FloorPlan = _generate(seed_value).plan
		var open_side: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
		for key in plan.keys:
			(
				assert_bool(open_side.has(key.room_index))
				. override_failure_message(
					"seed %d: %s is behind a locked door" % [seed_value, key.id]
				)
				. is_true()
			)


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


# --- Corridors ------------------------------------------------------------


func test_a_floor_is_grown_with_passages_in_it_rather_than_as_a_blob() -> void:
	# Growth alternates between wandering, which makes a cluster of chambers, and
	# committing to a direction, which makes a passage. Without the second half a
	# forty eight room floor is an undifferentiated blob with nowhere in it that
	# reads as being between places, which is what the bible's floor size
	# constraint is trying to avoid.
	var config: FloorConfig = _config()
	var bare: int = 0

	for seed_value in range(1, 21):
		var plan: FloorPlan = _generate(seed_value, config).plan
		assert_object(plan).is_not_null()
		if _passage_cells(plan) == 0:
			bare += 1

	(
		assert_int(bare)
		. override_failure_message("%d of 20 floors were grown with no passage in them" % bare)
		. is_equal(0)
	)


func test_a_passage_cell_can_only_be_filled_by_a_passage_template() -> void:
	# The layout does not label corridors and nothing needs it to. A cell with
	# exactly two opposite doors is a shape only the choke and the gallery are
	# willing to take, so the passages get passage art by compatibility alone.
	# This holds the other half: that both orientations have a template, which
	# they did not until the gallery was drawn.
	var orientations: Dictionary = {
		RoomSide.Side.NORTH | RoomSide.Side.SOUTH: false,
		RoomSide.Side.EAST | RoomSide.Side.WEST: false,
	}
	for template in _config().room_templates:
		if template.purpose != RoomDefinition.Purpose.CHOKE:
			continue
		for mask: int in orientations.keys():
			if template.accepts(mask):
				orientations[mask] = true

	for mask: int in orientations.keys():
		(
			assert_bool(orientations[mask])
			. override_failure_message("no passage template accepts doors %d" % mask)
			. is_true()
		)


func test_the_shipped_floors_offer_more_content_points_than_they_fill() -> void:
	# Trap, enemy and container counts are floor-wide totals sampled by shuffle
	# and truncate. They were absolute numbers tuned for a twelve room floor, so
	# at forty eight they have to stay below what the templates authored or the
	# sampling stops being a sampling and every authored point is used.
	var config: FloorConfig = _config()
	var plan: FloorPlan = _generate(4242, config).plan
	assert_object(plan).is_not_null()

	var hazards: int = 0
	var spawns: int = 0
	var loot: int = 0
	for room in plan.rooms:
		hazards += room.definition.hazard_points.size()
		spawns += room.definition.enemy_spawns.size()
		loot += room.definition.loot_points.size()

	assert_int(config.trap_count).is_less(hazards)
	assert_int(config.enemy_count).is_less(spawns)
	assert_int(config.container_count).is_less(loot)


## Cells whose doors are exactly one opposite pair, which is what a passage is.
func _passage_cells(plan: FloorPlan) -> int:
	var found: int = 0
	for room in plan.rooms:
		var mask: int = room.door_mask
		if mask == RoomSide.Side.NORTH | RoomSide.Side.SOUTH:
			found += 1
		elif mask == RoomSide.Side.EAST | RoomSide.Side.WEST:
			found += 1
	return found


func test_a_floor_gets_the_locks_it_asks_for_and_a_key_for_each() -> void:
	# The generator puts a door back when locking it would strand something, so
	# a floor with nowhere safe to lock quietly gets fewer locks. That is the
	# right failure, and it would also hide a bug where the safety test rejects
	# almost everything, so the count is asserted rather than assumed.
	var config: FloorConfig = _config()
	var short: PackedStringArray = PackedStringArray()

	for seed_value in range(1, 26):
		var plan: FloorPlan = _generate(seed_value, config).plan
		assert_object(plan).is_not_null()

		var locked: Array[StringName] = []
		for door in plan.doors:
			if door.locked:
				locked.append(door.key_id)
		if locked.size() != config.locked_door_count:
			short.append("seed %d locked %d" % [seed_value, locked.size()])

		# One key per lock, and no key that opens two doors.
		assert_int(plan.keys.size()).is_equal(locked.size())
		var opened: Dictionary = {}
		for key in plan.keys:
			(
				assert_bool(locked.has(key.id))
				. override_failure_message("%s opens no door" % key.id)
				. is_true()
			)
			assert_bool(opened.has(key.id)).is_false()
			opened[key.id] = true

	(
		assert_array(short)
		. override_failure_message("floors short of their locks: %s" % [short])
		. is_empty()
	)
