class_name FloorGenerator
extends RefCounted
## Builds a floor plan from a seed.
##
## Graph first, geometry second, as the architecture requires. Cells are grown
## into a connected shape, a spanning tree guarantees every room is reachable,
## a few extra edges add loops, and only then are templates fitted to the
## connections each cell turned out to need.
##
## Every random choice comes from a named stream derived from the run seed, so
## arming traps cannot shift the layout and choosing templates cannot move the
## extraction point. Retries are streams too: attempt three is always attempt
## three, which keeps an awkward seed reproducible instead of timing dependent.


## Returned by [method generate] when no attempt produced a sound floor.
class Result:
	extends RefCounted

	var plan: FloorPlan = null
	var problems: PackedStringArray = PackedStringArray()
	var attempts: int = 0

	func is_ok() -> bool:
		return plan != null


## Generates a floor. Never returns an invalid plan: every candidate is checked
## by [FloorValidator] before being accepted.
##
## [param run_seed] is recorded on the plan so a misbehaving floor can be
## reproduced by starting a run with that number. It is passed separately
## because [param run_rng] is usually a derived stream, whose own seed is a
## hash nobody can type back in.
static func generate(
	config: FloorConfig, run_rng: DeterministicRng, depth: int = 1, run_seed: int = 0
) -> Result:
	var result: Result = Result.new()
	var recorded_seed: int = run_seed if run_seed != 0 else run_rng.get_seed()

	var config_problems: PackedStringArray = config.describe_problems()
	if not config_problems.is_empty():
		result.problems = config_problems
		return result

	for attempt in config.max_attempts:
		result.attempts = attempt + 1
		var rng: DeterministicRng = run_rng.derive("floor:%d:attempt:%d" % [depth, attempt])
		var candidate: FloorPlan = _attempt(config, rng, depth, recorded_seed)
		if candidate == null:
			continue

		var problems: PackedStringArray = FloorValidator.validate(candidate, config)
		if problems.is_empty():
			result.plan = candidate
			return result
		result.problems = problems

	if result.problems.is_empty():
		result.problems.append("no layout reached the required shape")
	return result


static func _attempt(
	config: FloorConfig, rng: DeterministicRng, depth: int, run_seed: int
) -> FloorPlan:
	var cells: Array[Vector2i] = _grow_cells(config, rng.derive("layout"))
	if cells.size() < config.room_count:
		return null

	var plan: FloorPlan = FloorPlan.new()
	plan.plan_seed = run_seed
	plan.depth = depth
	plan.cell_size = config.cell_size
	for cell in cells:
		plan.rooms.append(FloorPlan.PlacedRoom.new(cell))

	_connect(plan, config, rng.derive("connections"))
	if not _choose_endpoints(plan, config):
		return null
	if not _assign_templates(plan, config, rng.derive("templates")):
		return null

	_place_locks(plan, config, rng.derive("locks"))
	_place_contents(plan, config, rng.derive("contents"))
	_resolve_positions(plan)
	return plan


## Grows a connected shape of cells: clusters of rooms joined by straight runs.
##
## The old growth was a single random walk with a chance of jumping elsewhere,
## which at twelve rooms produced a plausible floor and at forty eight produced
## an undifferentiated blob. A blob has no corridors in it, and a floor with no
## corridors has nowhere that reads as being between places.
##
## So the walk alternates. It wanders for a few cells, which makes a chamber
## cluster, and then commits to one direction for a run, which makes a passage.
## A cell in the middle of a run has exactly two opposite neighbours, which is
## the shape `collapsed_choke` and `flooded_gallery` are the only templates
## willing to fill, so the corridors get corridor art without anything having to
## label them.
static func _grow_cells(config: FloorConfig, rng: DeterministicRng) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [Vector2i.ZERO]
	var taken: Dictionary = {Vector2i.ZERO: true}
	var head: Vector2i = Vector2i.ZERO
	var run: Vector2i = Vector2i.ZERO
	var run_left: int = 0

	var budget: int = config.room_count * 40
	while cells.size() < config.room_count and budget > 0:
		budget -= 1

		# Laying a run: keep going the same way while the way is clear.
		if run_left > 0:
			run_left -= 1
			var ahead: Vector2i = head + run
			if not taken.has(ahead):
				head = ahead
				taken[head] = true
				cells.append(head)
				continue
			run_left = 0

		var options: Array[Vector2i] = []
		for side in RoomSide.ORDER:
			var candidate: Vector2i = head + RoomSide.offset(side)
			if not taken.has(candidate):
				options.append(candidate)

		if options.is_empty() or rng.chance(config.branch_chance):
			head = rng.pick(cells)
			run_left = 0
			continue

		if rng.chance(config.corridor_chance):
			run = RoomSide.offset(rng.pick(RoomSide.ORDER))
			run_left = config.corridor_length
			continue

		head = rng.pick(options)
		taken[head] = true
		cells.append(head)

	return cells


## Builds a spanning tree over adjacent cells, then adds loops.
##
## The spanning tree is what makes connectivity a property of the algorithm
## rather than something to hope for and check afterwards.
static func _connect(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> void:
	var joined: Dictionary = {0: true}
	var frontier: Array[int] = [0]

	while joined.size() < plan.rooms.size() and not frontier.is_empty():
		var from_index: int = rng.pick(frontier)
		var candidates: Array[int] = []
		for side in RoomSide.ORDER:
			var neighbour: int = plan.room_at(plan.rooms[from_index].cell + RoomSide.offset(side))
			if neighbour != -1 and not joined.has(neighbour):
				candidates.append(neighbour)

		if candidates.is_empty():
			frontier.erase(from_index)
			continue

		var to_index: int = rng.pick(candidates)
		_add_door(plan, from_index, to_index)
		joined[to_index] = true
		frontier.append(to_index)

	_add_loops(plan, config, rng)


static func _add_loops(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> void:
	var spare: Array[Array] = []
	for index in plan.rooms.size():
		for side in RoomSide.ORDER:
			var neighbour: int = plan.room_at(plan.rooms[index].cell + RoomSide.offset(side))
			# Only one direction of each pair, so a pair is not offered twice.
			if neighbour > index and not _has_door(plan, index, neighbour):
				spare.append([index, neighbour])

	rng.shuffle(spare)
	for added in mini(config.extra_connections, spare.size()):
		_add_door(plan, spare[added][0], spare[added][1])


static func _add_door(plan: FloorPlan, from_index: int, to_index: int) -> void:
	var door: FloorPlan.Doorway = FloorPlan.Doorway.new()
	door.room_a = from_index
	door.room_b = to_index
	door.side_from_a = RoomSide.between(plan.rooms[from_index].cell, plan.rooms[to_index].cell)

	plan.doors.append(door)
	plan.rooms[from_index].door_mask |= door.side_from_a
	plan.rooms[to_index].door_mask |= RoomSide.opposite(door.side_from_a)


static func _has_door(plan: FloorPlan, a: int, b: int) -> bool:
	for door in plan.doors:
		if (door.room_a == a and door.room_b == b) or (door.room_a == b and door.room_b == a):
			return true
	return false


## Puts the extraction as far from the entrance as the floor allows.
##
## Distance is measured in doors passed through rather than in pixels, so a
## floor that folds back on itself still earns its route length.
static func _choose_endpoints(plan: FloorPlan, config: FloorConfig) -> bool:
	plan.entrance_index = 0

	var furthest: int = -1
	var furthest_distance: int = -1
	for index in plan.rooms.size():
		if index == plan.entrance_index:
			continue
		var distance: int = plan.route_length(plan.entrance_index, index)
		if distance > furthest_distance:
			furthest_distance = distance
			furthest = index

	if furthest == -1 or furthest_distance < config.min_route_length:
		return false

	plan.extraction_index = furthest
	plan.descent_index = _choose_descent(plan)
	return true


## The room the stairs down go in.
##
## The furthest room from the entrance that is neither the entrance nor the way
## out, so reaching the stairs is its own walk and going deeper is a real
## alternative to leaving rather than something found on the way to the gate.
static func _choose_descent(plan: FloorPlan) -> int:
	var best: int = -1
	var best_distance: int = -1

	for index in plan.rooms.size():
		if index == plan.entrance_index or index == plan.extraction_index:
			continue
		var distance: int = plan.route_length(plan.entrance_index, index)
		if distance > best_distance:
			best_distance = distance
			best = index

	return best


static func _assign_templates(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> bool:
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		var pool: Array[RoomDefinition] = _pool_for(plan, config, index)

		var compatible: Array[RoomDefinition] = []
		var weights: PackedFloat32Array = PackedFloat32Array()
		for template in pool:
			if template.accepts(room.door_mask):
				compatible.append(template)
				weights.append(maxf(template.weight, 0.0001))

		if compatible.is_empty():
			return false
		room.definition = compatible[rng.pick_weighted_index(weights)]

	return true


static func _pool_for(plan: FloorPlan, config: FloorConfig, index: int) -> Array[RoomDefinition]:
	if index == plan.entrance_index:
		return config.templates_for(RoomDefinition.Purpose.ENTRANCE)
	if index == plan.extraction_index:
		return config.templates_for(RoomDefinition.Purpose.EXTRACTION)

	var general: Array[RoomDefinition] = []
	for template in config.room_templates:
		if template.purpose in [RoomDefinition.Purpose.ENTRANCE, RoomDefinition.Purpose.EXTRACTION]:
			continue
		general.append(template)
	return general


## Locks doors, but only where extraction survives without any of the keys.
##
## A locked door that is the sole way out is not a choice, it is a dead run. The
## generator refuses to create one and [FloorValidator] checks the result
## independently rather than trusting this.
##
## Every key lies on the side of the floor reachable without opening anything,
## so the locks never gate each other. A chain of locks would be a richer floor
## and a much easier one to make unsolvable, and nothing in the design asks for
## one yet.
##
## Doors are tried in a shuffled order and a door that cannot be locked safely is
## put back, so a floor with nowhere safe to lock gets fewer locks rather than an
## unfinishable layout.
static func _place_locks(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> void:
	var order: Array[int] = []
	for index in plan.doors.size():
		order.append(index)
	rng.shuffle(order)

	var taken: Dictionary = {}
	for door_index in order:
		if plan.keys.size() >= config.locked_door_count:
			return

		var door: FloorPlan.Doorway = plan.doors[door_index]
		door.locked = true
		door.key_id = &"catacomb_key_%d" % (plan.keys.size() + 1)

		var key_room: int = _choose_key_room(plan, door, taken, rng)
		if key_room != -1 and _keys_survive(plan):
			plan.keys.append(FloorPlan.KeyDrop.new(key_room, door.key_id))
			taken[key_room] = true
			continue

		# Not a safe door to lock. Put it back and try another.
		door.locked = false
		door.key_id = &""


## Whether the floor still works with everything locked so far: extraction
## reachable without a key, and every key already placed still on the open side.
##
## Checked after each lock rather than once at the end, because locking a fifth
## door can strand the key to the second.
static func _keys_survive(plan: FloorPlan) -> bool:
	if plan.route_length(plan.entrance_index, plan.extraction_index, false) < 0:
		return false
	var open_side: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
	for key in plan.keys:
		if not open_side.has(key.room_index):
			return false
	return true


## A room this key can sit in: reachable from the entrance without opening any
## locked door, not the room the lock guards, and not already holding a key.
static func _choose_key_room(
	plan: FloorPlan, door: FloorPlan.Doorway, taken: Dictionary, rng: DeterministicRng
) -> int:
	var candidates: Array[int] = []
	for index in plan.reachable_rooms(plan.entrance_index, false):
		if index == plan.entrance_index or index == door.room_a or index == door.room_b:
			continue
		if not taken.has(index):
			candidates.append(index)
	if candidates.is_empty():
		return -1
	return rng.pick(candidates)


## Decides how lit each room is, and lights it.
##
## Per room rather than as a floor wide count. A fixed count spread across twelve
## rooms lit nothing recognisable: two braziers on a whole floor read as an
## unbroken black maze with no landmarks in it at all.
##
## Drawn sequentially from one stream in room order, which is the pattern the
## rest of this file uses for traps, creatures and containers.
static func _light_rooms(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> void:
	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		var origin: Vector2 = plan.cell_origin(room.cell)

		room.lighting = _roll_lighting(config, rng)
		# A run must not begin blind in a room the player has not earned yet.
		if index == plan.entrance_index and room.lighting == FloorPlan.Lighting.DARK:
			room.lighting = FloorPlan.Lighting.SPARSE

		var points: Array[Vector2] = room.definition.light_points
		if room.lighting == FloorPlan.Lighting.LIT:
			for point in points:
				room.lights.append(origin + point)
		elif room.lighting == FloorPlan.Lighting.SPARSE and not points.is_empty():
			var chosen: int = rng.next_int(0, points.size() - 1)
			room.lights.append(origin + points[chosen])

		# Sconces are a corridor's own lighting, rolled independently of the room
		# style so a dark corridor can still be marked and remembered.
		#
		# Corridors only. A sconce is mounted on a wall, and in a chamber the
		# walls are the corners, which are the one part of a lit room that has to
		# stay dark. Lighting a hall's corners took it from five percent dark to
		# one, and the dark corner check caught it.
		if room.definition.purpose != RoomDefinition.Purpose.CHOKE:
			continue

		for point in room.definition.sconce_points:
			if rng.chance(config.corridor_sconce_chance):
				room.sconces.append(origin + point)


## Which lighting style a room gets.
static func _roll_lighting(config: FloorConfig, rng: DeterministicRng) -> int:
	var roll: float = rng.next_float(0.0, 1.0)
	if roll < config.lit_room_chance:
		return FloorPlan.Lighting.LIT
	if roll < config.lit_room_chance + config.sparse_room_chance:
		return FloorPlan.Lighting.SPARSE
	return FloorPlan.Lighting.DARK


static func _place_contents(plan: FloorPlan, config: FloorConfig, rng: DeterministicRng) -> void:
	var trap_slots: Array[Array] = []
	var enemy_slots: Array[Array] = []
	var container_slots: Array[Array] = []

	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		var origin: Vector2 = plan.cell_origin(room.cell)

		# The entrance is left clear. Neither a trap nor a creature belongs in
		# the room a run begins in, before the player has taken a step.
		if index != plan.entrance_index:
			for point in room.definition.hazard_points:
				trap_slots.append([index, origin + point])
			for spawn in room.definition.enemy_spawns:
				enemy_slots.append([index, origin + spawn])
		# Containers are allowed in the entrance. The rule that keeps it clear is
		# about threats, and an urn is a reason to look around rather than a
		# danger to walk into before the player has taken a step.
		for point in room.definition.loot_points:
			container_slots.append([index, origin + point])

	rng.shuffle(trap_slots)
	for armed in mini(config.trap_count, trap_slots.size()):
		plan.rooms[trap_slots[armed][0]].traps.append(trap_slots[armed][1])

	_light_rooms(plan, config, rng.derive("lighting"))

	rng.shuffle(enemy_slots)
	for placed in mini(config.enemy_count, enemy_slots.size()):
		plan.rooms[enemy_slots[placed][0]].enemy_spawns.append(enemy_slots[placed][1])

	rng.shuffle(container_slots)
	for filled in mini(config.container_count, container_slots.size()):
		plan.rooms[container_slots[filled][0]].containers.append(container_slots[filled][1])

	# Loose gold on the loot points the containers left, in the order the shuffle
	# already put them in. Amounts come from a stream of their own, so adding gold
	# moved nothing that was placed before it.
	var gold_rng: DeterministicRng = rng.derive("gold")
	var first_free: int = mini(config.container_count, container_slots.size())
	var last_pile: int = mini(first_free + config.gold_pile_count, container_slots.size())
	for pile in range(first_free, last_pile):
		var room: FloorPlan.PlacedRoom = plan.rooms[container_slots[pile][0]]
		room.gold_piles.append(container_slots[pile][1])
		room.gold_amounts.append(_gold_amount(config, plan.depth, gold_rng))


## How much gold one loose pile holds at [param depth].
static func _gold_amount(config: FloorConfig, depth: int, rng: DeterministicRng) -> int:
	var low: int = maxi(1, mini(config.gold_pile_range.x, config.gold_pile_range.y))
	var high: int = maxi(low, maxi(config.gold_pile_range.x, config.gold_pile_range.y))
	var base: int = rng.next_int(low, high)
	var deeper: float = 1.0 + config.gold_pile_per_depth * float(maxi(0, depth - 1))
	return maxi(1, roundi(float(base) * deeper))


static func _resolve_positions(plan: FloorPlan) -> void:
	var entrance: FloorPlan.PlacedRoom = plan.rooms[plan.entrance_index]
	plan.entrance_position = (
		plan.cell_origin(entrance.cell) + entrance.definition.resolve_focal_point(plan.cell_size)
	)

	var extraction: FloorPlan.PlacedRoom = plan.rooms[plan.extraction_index]
	plan.extraction_position = (
		plan.cell_origin(extraction.cell)
		+ extraction.definition.resolve_focal_point(plan.cell_size)
	)

	if plan.descent_index != -1:
		var descent: FloorPlan.PlacedRoom = plan.rooms[plan.descent_index]
		plan.descent_position = (
			plan.cell_origin(descent.cell) + descent.definition.resolve_focal_point(plan.cell_size)
		)

	for key in plan.keys:
		var key_room: FloorPlan.PlacedRoom = plan.rooms[key.room_index]
		key.position = (
			plan.cell_origin(key_room.cell)
			+ key_room.definition.resolve_focal_point(plan.cell_size)
		)
