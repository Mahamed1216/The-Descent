class_name EntrancePicker
extends RefCounted
## Where the parties of an instance come in (decision 0054).
##
## The bible asks for several entrances, far apart on the room graph, so meeting another party is
## an event rather than the first thing that happens. Offline a floor has one entrance; an
## instance floor has up to six: the floor's own, then each room farthest from those already
## chosen, measured in doors passed through, as the way out is.
##
## Never the way out or the stairs down, and never a room that can only be reached through a
## locked door, so no party starts sealed in behind a key it does not have.


## The rooms [param count] parties can come in at, the floor's own entrance first. Fewer when the
## floor has fewer rooms to offer.
static func pick(plan: FloorPlan, count: int) -> PackedInt32Array:
	var chosen: PackedInt32Array = PackedInt32Array([plan.entrance_index])
	var open: PackedInt32Array = plan.reachable_rooms(plan.entrance_index, false)
	var nearest: Dictionary = distances_from(plan, plan.entrance_index)
	while chosen.size() < count:
		var best: int = -1
		var best_distance: int = -1
		for room in open:
			if chosen.has(room) or room == plan.extraction_index or room == plan.descent_index:
				continue
			var distance: int = int(nearest.get(room, -1))
			if distance > best_distance:
				best = room
				best_distance = distance
		if best == -1:
			break
		chosen.append(best)
		# Each room's distance to whichever chosen entrance is nearest it.
		var from_new: Dictionary = distances_from(plan, best)
		for room: int in nearest.keys():
			nearest[room] = mini(int(nearest[room]), int(from_new.get(room, nearest[room])))
	return chosen


## Where each of [param rooms] is come in at, in world pixels: its focal point, as the floor's own
## entrance is placed.
static func positions(plan: FloorPlan, rooms: PackedInt32Array) -> PackedVector2Array:
	var found: PackedVector2Array = PackedVector2Array()
	for index in rooms:
		var room: FloorPlan.PlacedRoom = plan.rooms[index]
		found.append(
			plan.cell_origin(room.cell) + room.definition.resolve_focal_point(plan.cell_size)
		)
	return found


## Which of [param entrances] (room indexes) the next party comes in at: the floor's own while
## nobody is inside, and otherwise the free one farthest from the entrances in [param taken]
## (positions in [param entrances]). -1 when every one is taken.
static func farthest_free(plan: FloorPlan, entrances: PackedInt32Array, taken: Array[int]) -> int:
	if taken.is_empty():
		return 0 if not entrances.is_empty() else -1
	var near_taken: Dictionary = {}
	for place in taken:
		var from_taken: Dictionary = distances_from(plan, entrances[place])
		for room: int in from_taken.keys():
			near_taken[room] = mini(
				int(near_taken.get(room, from_taken[room])), int(from_taken[room])
			)
	var best: int = -1
	var best_distance: int = -1
	for place in entrances.size():
		if taken.has(place):
			continue
		var distance: int = int(near_taken.get(entrances[place], -1))
		if distance > best_distance:
			best = place
			best_distance = distance
	return best


## Doors passed through from [param from_index] to every room, by room.
static func distances_from(plan: FloorPlan, from_index: int) -> Dictionary:
	var distance: Dictionary = {from_index: 0}
	var queue: Array[int] = [from_index]
	while not queue.is_empty():
		var current: int = queue.pop_front()
		for door in plan.doors_of(current):
			var next: int = door.other(current)
			if not distance.has(next):
				distance[next] = int(distance[current]) + 1
				queue.append(next)
	return distance
