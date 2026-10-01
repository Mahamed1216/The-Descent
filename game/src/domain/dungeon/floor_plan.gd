class_name FloorPlan
extends RefCounted
## The generated description of one dungeon floor.
##
## Plain data with no nodes in it. The builder turns it into a scene, the
## validator checks it, and the tests read it directly, so a floor can be
## generated and proven correct a hundred times over without building anything.
##
## Every plan records the seed it came from. A reported bug is reproduced by
## generating the same seed, which is why nothing here may come from an
## unseeded random source.

## How lit a room is.
##
## [b]DARK[/b] has nothing burning and is the default, because darkness is the
## game rather than the absence of content. [b]SPARSE[/b] has one brazier, which
## marks a room without making it safe. [b]LIT[/b] burns everything authored in
## it and is a landmark: somewhere to fight on your terms, and somewhere you can
## be seen doing it.
enum Lighting { DARK, SPARSE, LIT }

## Names matching [enum Lighting], for logs and test failures.
const LIGHTING_NAMES: Array[String] = ["dark", "sparse", "lit"]


## One room placed on the grid.
class PlacedRoom:
	extends RefCounted

	## Grid coordinates.
	var cell: Vector2i = Vector2i.ZERO
	## Template filling this cell.
	var definition: RoomDefinition = null
	## Sides that open, as a [RoomSide] mask.
	var door_mask: int = 0
	## Trap positions in world pixels.
	var traps: PackedVector2Array = PackedVector2Array()
	## Lit torch positions in world pixels.
	var lights: PackedVector2Array = PackedVector2Array()
	## Enemy spawn positions in world pixels.
	var enemy_spawns: PackedVector2Array = PackedVector2Array()
	## Searchable container positions in world pixels.
	var containers: PackedVector2Array = PackedVector2Array()
	## Loose gold on the floor: where each pile lies in world pixels, and how much
	## is in it, in the same order.
	var gold_piles: PackedVector2Array = PackedVector2Array()
	var gold_amounts: PackedInt32Array = PackedInt32Array()
	## Burning wall sconce positions in world pixels.
	var sconces: PackedVector2Array = PackedVector2Array()
	## How lit this room is, as a [enum FloorPlan.Lighting] value.
	var lighting: int = Lighting.DARK

	func _init(room_cell: Vector2i = Vector2i.ZERO) -> void:
		cell = room_cell


## One opening between two rooms. A door is a single thing seen from both sides,
## so it is stored once rather than once per room.
class Doorway:
	extends RefCounted

	## Index into [member FloorPlan.rooms].
	var room_a: int = -1
	## Index into [member FloorPlan.rooms].
	var room_b: int = -1
	## Side of [member room_a] that opens onto [member room_b].
	var side_from_a: int = 0
	## Whether the door starts locked.
	var locked: bool = false
	## Key that opens it. Empty when unlocked.
	var key_id: StringName = &""

	func other(room_index: int) -> int:
		return room_b if room_index == room_a else room_a


## One key, and where it lies.
##
## The door it opens is not stored here. A door holds its own `key_id` and that
## is the only binding: two copies of "which door does this open" would be two
## things that can disagree, and the disagreement would be a floor nobody can
## finish.
class KeyDrop:
	extends RefCounted

	## Index into [member FloorPlan.rooms].
	var room_index: int = -1
	## Matches the [member Doorway.key_id] of exactly one door.
	var id: StringName = &""
	## Where it lies, in world pixels.
	var position: Vector2 = Vector2.ZERO

	func _init(key_room: int = -1, key_id: StringName = &"") -> void:
		room_index = key_room
		id = key_id


var plan_seed: int = 0
var depth: int = 1
var cell_size: Vector2i = Vector2i(768, 576)
var rooms: Array[PlacedRoom] = []
var doors: Array[Doorway] = []
var entrance_index: int = -1
var extraction_index: int = -1

## Room holding the stairs down, or -1 on a floor with no way deeper.
##
## Deliberately a different room from the extraction point. If the way out and
## the way down were the same place, "extract or descend" would not be a decision
## about where to walk, only about which key to press when you arrived.
var descent_index: int = -1

## Every key lying on this floor, one per locked door. Empty when nothing is
## locked.
##
## A list rather than one key because a forty eight room floor with a single
## lock on it has a lock nobody meets. Each key opens exactly one door, so four
## locks are four separate errands rather than one key that opens everything.
var keys: Array[KeyDrop] = []

## Where the player starts, in world pixels.
var entrance_position: Vector2 = Vector2.ZERO
## Where the extraction point stands, in world pixels.
var extraction_position: Vector2 = Vector2.ZERO
## Where the stairs down stand, in world pixels.
var descent_position: Vector2 = Vector2.ZERO


## World position of a cell's top left corner.
func cell_origin(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * cell_size.x, cell.y * cell_size.y)


## Index of the room occupying [param cell], or -1.
func room_at(cell: Vector2i) -> int:
	for index in rooms.size():
		if rooms[index].cell == cell:
			return index
	return -1


## Doors touching [param room_index].
func doors_of(room_index: int) -> Array[Doorway]:
	var touching: Array[Doorway] = []
	for door in doors:
		if door.room_a == room_index or door.room_b == room_index:
			touching.append(door)
	return touching


## Rooms reachable from [param from_index].
##
## When [param through_locked] is false, locked doors are treated as walls,
## which is how the validator proves that a lock never seals off extraction.
func reachable_rooms(from_index: int, through_locked: bool = true) -> PackedInt32Array:
	var seen: Dictionary = {from_index: true}
	var queue: Array[int] = [from_index]

	while not queue.is_empty():
		var current: int = queue.pop_front()
		for door in doors_of(current):
			if door.locked and not through_locked:
				continue
			var next: int = door.other(current)
			if not seen.has(next):
				seen[next] = true
				queue.append(next)

	var result: PackedInt32Array = PackedInt32Array()
	for index: int in seen.keys():
		result.append(index)
	result.sort()
	return result


## Fewest rooms between [param from_index] and [param to_index], or -1 when
## there is no route. Counted in doors passed through.
func route_length(from_index: int, to_index: int, through_locked: bool = true) -> int:
	if from_index == to_index:
		return 0

	var distance: Dictionary = {from_index: 0}
	var queue: Array[int] = [from_index]

	while not queue.is_empty():
		var current: int = queue.pop_front()
		for door in doors_of(current):
			if door.locked and not through_locked:
				continue
			var next: int = door.other(current)
			if distance.has(next):
				continue
			distance[next] = int(distance[current]) + 1
			if next == to_index:
				return int(distance[next])
			queue.append(next)

	return -1


## Total traps armed on this floor.
func trap_count() -> int:
	var total: int = 0
	for room in rooms:
		total += room.traps.size()
	return total


## Total searchable containers placed on this floor.
func container_count() -> int:
	var total: int = 0
	for room in rooms:
		total += room.containers.size()
	return total


## Summary for logs, bug reports and the run readout.
func describe() -> String:
	return (
		"floor %d, seed %d, %d rooms, %d doors, route %d, traps %d"
		% [
			depth,
			plan_seed,
			rooms.size(),
			doors.size(),
			route_length(entrance_index, extraction_index),
			trap_count(),
		]
	)
