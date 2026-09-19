extends GdUnitTestSuite
## Guards how much of a floor is lit, and how much is deliberately not.
##
## Split from the generator suite because lighting is its own decision with its
## own rules: it is the one part of generation that is judged by whether a room
## is worth walking into rather than by whether the floor is sound.
##
## The dark corner guarantee lives in [FloorValidator] and is exercised by the
## hundred seed sweep next door, because a room that floods is a floor that fails
## generation rather than a floor that looks wrong.

const CONFIG_PATH: String = "res://src/resources/dungeon/forgotten_catacombs.tres"


func _config() -> FloorConfig:
	return load(CONFIG_PATH).duplicate(true) as FloorConfig


func _plan(seed_value: int, config: FloorConfig) -> FloorPlan:
	return FloorGenerator.generate(config, DeterministicRng.new(seed_value), 1).plan


func test_most_of_the_floor_is_left_unlit() -> void:
	# An already lit floor would undo the darkness rule outright. Lighting is now
	# decided per room rather than as a floor wide count, so the assertion is
	# about how many rooms are dark rather than how many braziers exist.
	var config: FloorConfig = _config()

	# Measured across many floors rather than per seed. Twelve rooms is a small
	# sample and a single floor swings widely; asserting a per seed minimum would
	# be tuning the test to whichever seed was checked last.
	var rooms: int = 0
	var dark: int = 0
	var lit: int = 0

	for seed_value in range(1, 31):
		var plan: FloorPlan = _plan(seed_value, config)
		rooms += plan.rooms.size()
		for room in plan.rooms:
			if room.lighting == FloorPlan.Lighting.DARK:
				dark += 1
			elif room.lighting == FloorPlan.Lighting.LIT:
				lit += 1

	(
		assert_float(float(dark) / float(rooms))
		. override_failure_message(
			"only %d of %d rooms across thirty floors are dark" % [dark, rooms]
		)
		. is_greater(0.3)
	)
	(
		assert_float(float(lit) / float(rooms))
		. override_failure_message(
			"%d of %d rooms are fully lit, which is not a dungeon" % [lit, rooms]
		)
		. is_less(0.4)
	)


func test_no_single_floor_is_lit_end_to_end() -> void:
	# The aggregate above would still pass if one floor in thirty were a well lit
	# museum, so every floor is checked for somewhere unlit to move through.
	#
	# Deliberately a low bar. At a quarter chance over twelve rooms, six or more
	# fully lit rooms turns up on about one seed in twenty by pure chance, so
	# demanding a mostly dark floor every time fails on ordinary variance rather
	# than on a bug. What is actually unacceptable is a floor with nowhere dark
	# left at all.
	var config: FloorConfig = _config()
	for seed_value in range(1, 31):
		var plan: FloorPlan = _plan(seed_value, config)
		var unlit: int = 0
		for room in plan.rooms:
			if room.lighting != FloorPlan.Lighting.LIT:
				unlit += 1

		(
			assert_int(unlit)
			. override_failure_message(
				"seed %d left only %d of %d rooms unlit" % [seed_value, unlit, plan.rooms.size()]
			)
			. is_greater_equal(2)
		)


func test_a_floor_has_rooms_worth_walking_into() -> void:
	# The other half of the same rule. A floor that is uniformly black has no
	# landmarks in it, which is what two braziers spread across twelve rooms
	# actually produced.
	var config: FloorConfig = _config()
	var seen_lit: int = 0

	for seed_value in range(1, 25):
		var plan: FloorPlan = _plan(seed_value, config)
		for room in plan.rooms:
			if room.lighting == FloorPlan.Lighting.LIT:
				seen_lit += 1

	(
		assert_int(seen_lit)
		. override_failure_message("no room on any of twenty four floors was lit")
		. is_greater(0)
	)


func test_the_entrance_is_never_pitch_dark() -> void:
	# A run must not begin blind in a room the player has not earned yet.
	var config: FloorConfig = _config()
	for seed_value in range(1, 30):
		var plan: FloorPlan = _plan(seed_value, config)
		var entrance: FloorPlan.PlacedRoom = plan.rooms[plan.entrance_index]
		(
			assert_int(entrance.lighting)
			. override_failure_message("seed %d starts the run in the dark" % seed_value)
			. is_not_equal(FloorPlan.Lighting.DARK)
		)


func test_sconces_only_appear_in_corridors() -> void:
	# A sconce is mounted on a wall, and in a chamber the walls are the corners,
	# which are the one part of a lit room that has to stay dark.
	var config: FloorConfig = _config()
	for seed_value in range(1, 20):
		var plan: FloorPlan = _plan(seed_value, config)
		for room in plan.rooms:
			if room.sconces.is_empty():
				continue
			(
				assert_int(room.definition.purpose)
				. override_failure_message("a %s room was given wall sconces" % room.definition.id)
				. is_equal(RoomDefinition.Purpose.CHOKE)
			)


func test_some_corridors_actually_get_a_sconce() -> void:
	# The test above only inspects rooms that have sconces, so it passes
	# perfectly if none are ever placed. This is the half that would notice.
	var config: FloorConfig = _config()
	var corridors: int = 0
	var lit_corridors: int = 0

	for seed_value in range(1, 41):
		var plan: FloorPlan = _plan(seed_value, config)
		for room in plan.rooms:
			if room.definition.purpose != RoomDefinition.Purpose.CHOKE:
				continue
			corridors += 1
			if not room.sconces.is_empty():
				lit_corridors += 1

	(
		assert_int(corridors)
		. override_failure_message(
			"forty floors contained no corridor at all, so sconces have nowhere to go"
		)
		. is_greater(0)
	)
	(
		assert_int(lit_corridors)
		. override_failure_message(
			"none of %d corridors across forty floors had a sconce burning" % corridors
		)
		. is_greater(0)
	)


# --- Somewhere dark to stand -------------------------------------------------


## One room, lit by a brazier at each of [param lights], with a block of stone
## filling its north west quarter.
func _walled_room(config: FloorConfig, lights: Array[Vector2]) -> FloorPlan:
	var template: RoomDefinition = RoomDefinition.new()
	template.id = &"probe"
	template.interior_walls = [Rect2(64, 64, 256, 256)]

	var room: FloorPlan.PlacedRoom = FloorPlan.PlacedRoom.new(Vector2i.ZERO)
	room.definition = template
	room.lighting = FloorPlan.Lighting.LIT
	for light in lights:
		room.lights.append(light)

	var plan: FloorPlan = FloorPlan.new()
	plan.cell_size = config.cell_size
	plan.rooms = [room]
	return plan


## Braziers dense enough to reach every corner of the open floor.
func _every_corner() -> Array[Vector2]:
	var lights: Array[Vector2] = []
	for y in [192, 384]:
		for x in [192, 384, 576]:
			lights.append(Vector2(x, y))
	return lights


func test_darkness_inside_a_wall_is_not_somewhere_to_stand() -> void:
	# The room is lit to every corner, so the only unlit samples in it are inside
	# the stone. A rule that counted those would pass a room that floods, which is
	# the one thing it exists to stop, and stepped corners are made of exactly that
	# stone.
	var config: FloorConfig = _config()
	var problems: PackedStringArray = FloorValidator.check_lighting(
		_walled_room(config, _every_corner()), config
	)
	assert_str("\n".join(problems)).contains("no dark patch")


func test_a_real_dark_corner_still_passes() -> void:
	# The same room lit from its north end only. The floor along the south wall is
	# open, out of reach of every brazier, and a body can stand in it.
	var config: FloorConfig = _config()
	var north: Array[Vector2] = [Vector2(384, 192)]
	assert_array(FloorValidator.check_lighting(_walled_room(config, north), config)).is_empty()
