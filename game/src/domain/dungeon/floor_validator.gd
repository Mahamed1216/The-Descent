class_name FloorValidator
extends RefCounted
## Independent checks on a generated floor.
##
## Deliberately does not trust the generator. The generator tries to avoid
## locking the only route to extraction; this proves it did, by walking the
## graph again from scratch. A floor that fails here is thrown away and
## regenerated rather than shipped to a player.
##
## The architecture names the properties that must hold: connectivity,
## extraction reachability, door alignment, spawn safety and minimum route
## length. Each is one function below.

## Margin kept between a spawn and any wall, in pixels, so an actor is never
## placed inside geometry it then has to be pushed out of.
const SPAWN_CLEARANCE: float = 28.0


## Every problem with [param plan]. Empty means the floor is sound.
static func validate(plan: FloorPlan, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	problems.append_array(check_structure(plan, config))
	if not problems.is_empty():
		# Later checks index into rooms and doors, so a malformed plan stops
		# here rather than producing a cascade of confusing failures.
		return problems

	problems.append_array(check_connectivity(plan))
	problems.append_array(check_extraction(plan, config))
	problems.append_array(check_lighting(plan, config))
	problems.append_array(check_doors(plan))
	problems.append_array(check_templates(plan))
	problems.append_array(check_spawns(plan, config))
	return problems


## Room and door counts, and that the endpoints exist and differ.
static func check_structure(plan: FloorPlan, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	if plan.rooms.size() != config.room_count:
		problems.append("expected %d rooms, got %d" % [config.room_count, plan.rooms.size()])
	if plan.entrance_index < 0 or plan.entrance_index >= plan.rooms.size():
		problems.append("entrance index %d is out of range" % plan.entrance_index)
	if plan.extraction_index < 0 or plan.extraction_index >= plan.rooms.size():
		problems.append("extraction index %d is out of range" % plan.extraction_index)
	if plan.entrance_index == plan.extraction_index:
		problems.append("entrance and extraction are the same room")

	# The stairs are what make "extract or descend" a decision about where to
	# walk. Sharing a room with the gate, or being unreachable, quietly turns
	# that choice back into a single destination.
	if plan.descent_index < 0 or plan.descent_index >= plan.rooms.size():
		problems.append("descent index %d is out of range" % plan.descent_index)
	elif plan.descent_index == plan.extraction_index:
		problems.append("the stairs down and the way out are the same room")
	elif plan.descent_index == plan.entrance_index:
		problems.append("the stairs down are in the room the run starts in")
	elif plan.route_length(plan.entrance_index, plan.descent_index) < 0:
		problems.append("the stairs down are unreachable")

	var seen_cells: Dictionary = {}
	for index in plan.rooms.size():
		var cell: Vector2i = plan.rooms[index].cell
		if seen_cells.has(cell):
			problems.append("two rooms occupy cell %s" % cell)
		seen_cells[cell] = true
		if plan.rooms[index].definition == null:
			problems.append("room %d has no template" % index)

	return problems


## Every room reachable from the entrance.
static func check_connectivity(plan: FloorPlan) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var reachable: PackedInt32Array = plan.reachable_rooms(plan.entrance_index)

	if reachable.size() != plan.rooms.size():
		problems.append("only %d of %d rooms are reachable" % [reachable.size(), plan.rooms.size()])
	return problems


## Extraction reachable, far enough away, and never sealed behind a lock.
static func check_extraction(plan: FloorPlan, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	var route: int = plan.route_length(plan.entrance_index, plan.extraction_index)
	if route < 0:
		problems.append("extraction is unreachable")
		return problems
	if route < config.min_route_length:
		problems.append("route to extraction is %d, needs %d" % [route, config.min_route_length])

	# The rule that makes a locked route a choice rather than a dead run.
	var unlocked_route: int = plan.route_length(plan.entrance_index, plan.extraction_index, false)
	if unlocked_route < 0:
		problems.append("a locked door is the only route to extraction")

	# Every key, not just the first: locking a fifth door can strand the key to
	# the second, and a floor where one key of four is unreachable is as dead as
	# a floor with no key at all.
	var key_reachable: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
	for key in plan.keys:
		if not key_reachable.has(key.room_index):
			problems.append("%s is behind a locked door" % key.id)

	return problems


## Doors agree from both sides and connect genuinely adjacent cells.
##
## This is what "door alignment" means once perimeter walls are generated from
## the door mask: if the two rooms disagree about which sides open, the builder
## punches a gap in one wall and not the other.
static func check_doors(plan: FloorPlan) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	for door in plan.doors:
		var room_a: FloorPlan.PlacedRoom = plan.rooms[door.room_a]
		var room_b: FloorPlan.PlacedRoom = plan.rooms[door.room_b]

		var expected: int = RoomSide.between(room_a.cell, room_b.cell)
		if expected == 0:
			problems.append("door joins non-adjacent cells %s and %s" % [room_a.cell, room_b.cell])
			continue
		if door.side_from_a != expected:
			problems.append(
				"door between %s and %s faces the wrong way" % [room_a.cell, room_b.cell]
			)
		if not RoomSide.has(room_a.door_mask, door.side_from_a):
			problems.append("room %d is missing its opening" % door.room_a)
		if not RoomSide.has(room_b.door_mask, RoomSide.opposite(door.side_from_a)):
			problems.append("room %d is missing its matching opening" % door.room_b)
		if door.locked and door.key_id == &"":
			problems.append("a locked door has no key")

	# An opening that leads nowhere would be a hole in a wall onto blackness.
	for index in plan.rooms.size():
		for side in RoomSide.to_array(plan.rooms[index].door_mask):
			var neighbour: int = plan.room_at(plan.rooms[index].cell + RoomSide.offset(side))
			if neighbour == -1:
				problems.append("room %d opens onto empty space" % index)

	return problems


## Each room's template actually accepts the doors that room ended up with.
static func check_templates(plan: FloorPlan) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		if not room.definition.accepts(room.door_mask):
			problems.append(
				(
					"room %d uses %s, which does not accept %s"
					% [index, room.definition.id, RoomSide.to_string_mask(room.door_mask)]
				)
			)

	if plan.rooms[plan.entrance_index].definition.purpose != RoomDefinition.Purpose.ENTRANCE:
		problems.append("the entrance room is not an entrance template")
	if plan.rooms[plan.extraction_index].definition.purpose != RoomDefinition.Purpose.EXTRACTION:
		problems.append("the extraction room is not an extraction template")

	return problems


## Nothing is placed inside a wall, and the player does not start on a trap.
## Every fully lit room still has somewhere dark to stand.
##
## The design bible asks for rooms that are lit and rooms that are not, and for
## the lit ones to keep corners a careful player can use. A room that floods
## completely leaves a stealth build nowhere to go, and nothing else in the build
## would ever complain about it: a too-bright room looks finished.
##
## Measured against [member FloorConfig.light_radius], which is the same radius
## the builder gives a brazier. If those two numbers ever drifted apart this
## check would be proving something about a floor nobody plays.
static func check_lighting(plan: FloorPlan, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		if room.lighting != FloorPlan.Lighting.LIT:
			continue

		var patch: float = _largest_dark_patch(plan, config, room)
		if patch < config.min_dark_patch_area:
			problems.append(
				(
					"lit room %d has no dark patch bigger than %d px2, needs %d"
					% [index, roundi(patch), roundi(config.min_dark_patch_area)]
				)
			)

	return problems


## Area of the largest unbroken patch of darkness a body can stand in, in square
## pixels.
##
## Sampled on a sixteen pixel grid and flood filled, rather than measuring total
## unlit area. Total area is the wrong question: a scattering of unlit pixels
## between two braziers can add up to a tenth of a room and hide nobody, while
## one corner a player fits in is worth all of it.
##
## A sample inside a wall, a pit or a prop is not dark, it is solid, and it breaks
## the patch rather than filling it. Without that, a room whose corners are stepped
## in stone would pass this rule on darkness nobody can ever stand in, which is the
## rule saying yes to exactly what it exists to forbid.
static func _largest_dark_patch(
	plan: FloorPlan, config: FloorConfig, room: FloorPlan.PlacedRoom
) -> float:
	var origin: Vector2 = plan.cell_origin(room.cell)
	var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
	var step: float = 32.0

	var columns: int = int(interior.size.x / step)
	var rows: int = int(interior.size.y / step)
	if columns <= 0 or rows <= 0:
		return 0.0

	var dark: PackedByteArray = PackedByteArray()
	dark.resize(columns * rows)
	for row in rows:
		for column in columns:
			var local: Vector2 = (
				interior.position + Vector2(float(column) * step, float(row) * step)
			)
			var standable: bool = not TemplateGeometry.is_blocked(room.definition, config, local)
			var lit: bool = _is_lit(origin + local, config, room)
			dark[row * columns + column] = 1 if standable and not lit else 0

	var largest: int = 0
	for cell in dark.size():
		largest = maxi(largest, _flood(dark, columns, rows, cell))

	return float(largest) * step * step


## Consumes the connected dark region containing [param start], returning its
## size in cells. Visited cells are cleared, so each region is counted once.
static func _flood(dark: PackedByteArray, columns: int, rows: int, start: int) -> int:
	if dark[start] == 0:
		return 0

	var pending: Array[int] = [start]
	dark[start] = 0
	var size: int = 0

	while not pending.is_empty():
		var cell: int = pending.pop_back()
		size += 1

		var column: int = cell % columns
		var row: int = cell / columns
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var next_column: int = column + step.x
			var next_row: int = row + step.y
			if next_column < 0 or next_row < 0 or next_column >= columns or next_row >= rows:
				continue
			var neighbour: int = next_row * columns + next_column
			if dark[neighbour] == 1:
				dark[neighbour] = 0
				pending.append(neighbour)

	return size


## Whether any light in [param room] reaches [param point].
static func _is_lit(point: Vector2, config: FloorConfig, room: FloorPlan.PlacedRoom) -> bool:
	for light in room.lights:
		if point.distance_to(light) <= config.light_radius:
			return true
	for sconce in room.sconces:
		if point.distance_to(sconce) <= config.sconce_radius:
			return true
	return false


static func check_spawns(plan: FloorPlan, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	if _is_inside_geometry(plan, config, plan.entrance_index, plan.entrance_position):
		problems.append("the player spawn is inside geometry")
	if _is_inside_geometry(plan, config, plan.extraction_index, plan.extraction_position):
		problems.append("the extraction point is inside geometry")
	# Both stand at a room's focal point. Neither was checked, and the ossuary's
	# focal point sat inside its own central pillar, so a key placed there could
	# not be picked up and stairs placed there could not be taken.
	if plan.descent_index != -1:
		if _is_inside_geometry(plan, config, plan.descent_index, plan.descent_position):
			problems.append("the stairs down are inside geometry")
	for key in plan.keys:
		if _is_inside_geometry(plan, config, key.room_index, key.position):
			problems.append("%s is inside geometry" % key.id)

	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		for trap in room.traps:
			if _is_inside_geometry(plan, config, index, trap):
				problems.append("a trap in room %d is inside geometry" % index)
			if trap.distance_to(plan.entrance_position) < SPAWN_CLEARANCE:
				problems.append("a trap is on the player spawn")
		for spawn in room.enemy_spawns:
			if _is_inside_geometry(plan, config, index, spawn):
				problems.append("an enemy spawn in room %d is inside geometry" % index)
		# Containers are allowed in the entrance, unlike traps. An urn is a reason
		# to look around rather than something to walk into, so only its geometry
		# is checked.
		for container in room.containers:
			if _is_inside_geometry(plan, config, index, container):
				problems.append("a container in room %d is inside geometry" % index)
		# A light inside a wall is shadowed by that wall and lights nothing.
		for light in room.lights:
			var local: Vector2 = light - plan.cell_origin(room.cell)
			if TemplateGeometry.is_inside_wall(room.definition, config, local):
				problems.append("a light in room %d is inside a wall" % index)

	if plan.rooms[plan.entrance_index].traps.size() > 0:
		problems.append("the entrance room is trapped")

	return problems


## Whether [param world_position] is inside or against a wall of its room, by the
## same rule [TemplateGeometry] holds every template to.
static func _is_inside_geometry(
	plan: FloorPlan, config: FloorConfig, room_index: int, world_position: Vector2
) -> bool:
	var room: FloorPlan.PlacedRoom = plan.rooms[room_index]
	var local: Vector2 = world_position - plan.cell_origin(room.cell)
	return TemplateGeometry.is_blocked(room.definition, config, local)
