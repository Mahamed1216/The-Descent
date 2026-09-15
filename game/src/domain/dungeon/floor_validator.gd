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
const SPAWN_CLEARANCE: float = 7.0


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
	problems.append_array(check_doors(plan))
	problems.append_array(check_templates(plan))
	problems.append_array(check_spawns(plan))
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

	if plan.key_room_index != -1:
		var key_reachable: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
		if not key_reachable.has(plan.key_room_index):
			problems.append("the key is behind the door it opens")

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
static func check_spawns(plan: FloorPlan) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()

	if _is_inside_geometry(plan, plan.entrance_index, plan.entrance_position):
		problems.append("the player spawn is inside geometry")
	if _is_inside_geometry(plan, plan.extraction_index, plan.extraction_position):
		problems.append("the extraction point is inside geometry")

	for index in plan.rooms.size():
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		for trap in room.traps:
			if _is_inside_geometry(plan, index, trap):
				problems.append("a trap in room %d is inside geometry" % index)
			if trap.distance_to(plan.entrance_position) < SPAWN_CLEARANCE:
				problems.append("a trap is on the player spawn")
		for spawn in room.enemy_spawns:
			if _is_inside_geometry(plan, index, spawn):
				problems.append("an enemy spawn in room %d is inside geometry" % index)

	if plan.rooms[plan.entrance_index].traps.size() > 0:
		problems.append("the entrance room is trapped")

	return problems


## Whether [param world_position] sits inside an interior wall of its room, or
## too close to the cell edge where the generated perimeter runs.
static func _is_inside_geometry(plan: FloorPlan, room_index: int, world_position: Vector2) -> bool:
	var room: FloorPlan.PlacedRoom = plan.rooms[room_index]
	var origin: Vector2 = plan.cell_origin(room.cell)
	var local: Vector2 = world_position - origin

	var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(plan.cell_size)).grow(-SPAWN_CLEARANCE * 2.0)
	if not bounds.has_point(local):
		return true

	for wall in room.definition.interior_walls:
		if wall.grow(SPAWN_CLEARANCE).has_point(local):
			return true
	return false
