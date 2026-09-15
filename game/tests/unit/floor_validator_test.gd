extends GdUnitTestSuite
## Guards the validator itself.
##
## The hundred seed acceptance test asserts that no floor has problems. That
## proves nothing unless the validator can actually find a problem, so every
## check is fed a plan that deliberately breaks it. A validator that always
## returned an empty list would pass the acceptance test and ship broken floors.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"


func _config() -> FloorConfig:
	return load(CONFIG_PATH).duplicate(true) as FloorConfig


func _plan(seed_value: int = 7) -> FloorPlan:
	return FloorGenerator.generate(_config(), DeterministicRng.new(seed_value), 1).plan


func test_a_freshly_generated_floor_has_no_problems() -> void:
	assert_array(FloorValidator.validate(_plan(), _config())).is_empty()


func test_an_unreachable_room_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var config: FloorConfig = _config()

	# Cut every door touching a room that is not an endpoint.
	var orphan: int = -1
	for index in plan.rooms.size():
		if index != plan.entrance_index and index != plan.extraction_index:
			orphan = index
			break

	var kept: Array[FloorPlan.Doorway] = []
	for door in plan.doors:
		if door.room_a != orphan and door.room_b != orphan:
			kept.append(door)
	plan.doors = kept
	plan.rooms[orphan].door_mask = RoomSide.NONE

	var problems: PackedStringArray = FloorValidator.validate(plan, config)
	assert_array(problems).is_not_empty()
	assert_str("\n".join(problems)).contains("reachable")


func test_unreachable_extraction_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var kept: Array[FloorPlan.Doorway] = []
	for door in plan.doors:
		if door.room_a != plan.extraction_index and door.room_b != plan.extraction_index:
			kept.append(door)
	plan.doors = kept
	plan.rooms[plan.extraction_index].door_mask = RoomSide.NONE

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("unreachable")


func test_a_lock_sealing_the_only_route_is_caught() -> void:
	# The rule that matters most: the generator avoids this, and the validator
	# must be able to detect it independently.
	var plan: FloorPlan = _plan()
	for door in plan.doors:
		door.locked = true
		door.key_id = &"catacomb_key"

	var problems: PackedStringArray = FloorValidator.validate(plan, _config())
	assert_str("\n".join(problems)).contains("locked door is the only route")


func test_a_locked_door_without_a_key_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var target: FloorPlan.Doorway = null
	for door in plan.doors:
		if not door.locked:
			target = door
			break

	target.locked = true
	target.key_id = &""
	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("no key")


func test_a_route_that_is_too_short_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var config: FloorConfig = _config()
	config.min_route_length = plan.rooms.size() + 5

	assert_str("\n".join(FloorValidator.validate(plan, config))).contains("route to extraction")


func test_a_misaligned_door_is_caught() -> void:
	# Door alignment: if the two rooms disagree about which sides open, the
	# builder punches a gap in one wall and not the other.
	var plan: FloorPlan = _plan()
	var door: FloorPlan.Doorway = plan.doors[0]
	plan.rooms[door.room_b].door_mask &= ~RoomSide.opposite(door.side_from_a)

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("matching opening")


func test_a_door_facing_the_wrong_way_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var door: FloorPlan.Doorway = plan.doors[0]
	door.side_from_a = RoomSide.opposite(door.side_from_a)

	assert_array(FloorValidator.validate(plan, _config())).is_not_empty()


func test_an_opening_onto_empty_space_is_caught() -> void:
	var plan: FloorPlan = _plan()
	# Open a side with no room behind it.
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		for side in RoomSide.ORDER:
			if plan.room_at(room.cell + RoomSide.offset(side)) == -1:
				room.door_mask |= side
				assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains(
					"empty space"
				)
				return
	fail("no room had a free side to test with")


func test_an_incompatible_template_is_caught() -> void:
	var plan: FloorPlan = _plan()
	var corridor: RoomDefinition = load("res://src/resources/dungeon/rooms/collapsed_choke.tres")

	# Force the corridor template into a room it cannot accept.
	for index in plan.rooms.size():
		if index == plan.entrance_index or index == plan.extraction_index:
			continue
		if corridor.accepts(plan.rooms[index].door_mask):
			continue
		plan.rooms[index].definition = corridor
		assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("does not accept")
		return
	fail("every room happened to accept the corridor template")


func test_a_spawn_inside_a_wall_is_caught() -> void:
	var plan: FloorPlan = _plan()
	# The very corner of the cell is where the generated perimeter wall runs.
	plan.entrance_position = plan.cell_origin(plan.rooms[plan.entrance_index].cell)

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains(
		"player spawn is inside geometry"
	)


func test_a_trap_on_the_player_spawn_is_caught() -> void:
	var plan: FloorPlan = _plan()
	# Traps are kept out of the entrance room entirely, so this also trips that.
	plan.rooms[plan.entrance_index].traps.append(plan.entrance_position)

	var problems: PackedStringArray = FloorValidator.validate(plan, _config())
	assert_str("\n".join(problems)).contains("entrance room is trapped")


func test_duplicate_cells_are_caught() -> void:
	var plan: FloorPlan = _plan()
	plan.rooms[2].cell = plan.rooms[1].cell

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("two rooms occupy")


func test_the_endpoints_being_the_same_room_is_caught() -> void:
	var plan: FloorPlan = _plan()
	plan.extraction_index = plan.entrance_index

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("same room")


func test_a_room_without_a_template_is_caught() -> void:
	var plan: FloorPlan = _plan()
	plan.rooms[1].definition = null

	assert_str("\n".join(FloorValidator.validate(plan, _config()))).contains("no template")


func test_structural_problems_stop_before_the_deeper_checks() -> void:
	# A malformed plan must report its cause rather than a cascade of confusing
	# consequences from checks that then index into it.
	var plan: FloorPlan = _plan()
	plan.entrance_index = 999

	var problems: PackedStringArray = FloorValidator.validate(plan, _config())
	assert_array(problems).is_not_empty()
	assert_str("\n".join(problems)).contains("out of range")
