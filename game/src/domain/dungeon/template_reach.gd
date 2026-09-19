class_name TemplateReach
extends RefCounted
## Whether a body can walk everywhere a room template expects it to.
##
## Walls, pits and blocking props each check out on their own and can still add
## up to a room with a doorway nobody can walk from, a loot point walled in by
## furniture, or a chasm that splits the floor with no way across. The floor graph
## would still call the room connected. This walks it.
##
## A body is a circle of [constant BODY_RADIUS]. The room is sampled on a grid, a
## sample is walkable when a body centred there touches nothing, and every doorway
## the template allows, its focal point and every point it places things at must
## lie in one connected region.

## The player's body radius. `world_scale_invariants_test.gd` checks it still
## matches the player's collision shape.
const BODY_RADIUS: float = 20.0

## Distance between samples. Finer than a body, so a gap a body fits through
## always has a sample in it.
const STEP: float = 16.0

## How far a point may be from its nearest walkable sample and still count as
## standing there.
const SNAP: float = 24.0


## Every problem with walking [param template] under [param config].
static func describe_problems(template: RoomDefinition, config: FloorConfig) -> PackedStringArray:
	var problems: PackedStringArray = PackedStringArray()
	var size: Vector2 = Vector2(config.cell_size)
	var columns: int = int(size.x / STEP)
	var rows: int = int(size.y / STEP)
	var walkable: PackedByteArray = _walkable(template, config, columns, rows)

	var targets: Dictionary = {}
	for door in _doorways(template, config):
		targets["doorway %s" % door] = door
	targets["focal point"] = template.resolve_focal_point(config.cell_size)
	for point in template.enemy_spawns:
		targets["enemy spawn %s" % point] = point
	for point in template.loot_points:
		targets["loot point %s" % point] = point
	for point in template.hazard_points:
		targets["hazard point %s" % point] = point

	var region: PackedByteArray = PackedByteArray()
	for label: String in targets.keys():
		var sample: int = _nearest_walkable(targets[label], walkable, columns, rows)
		if sample == -1:
			problems.append("%s: no body can stand at its %s" % [template.id, label])
			continue
		if region.is_empty():
			region = _flood(walkable, columns, rows, sample)
		elif region[sample] == 0:
			problems.append("%s: its %s cannot be walked to" % [template.id, label])
	return problems


static func _walkable(
	template: RoomDefinition, config: FloorConfig, columns: int, rows: int
) -> PackedByteArray:
	var margin: float = float(config.wall_thickness) + BODY_RADIUS
	var open: Rect2 = Rect2(Vector2.ZERO, Vector2(config.cell_size)).grow(-margin)
	var grown: Array[Rect2] = []
	for obstacle in TemplateGeometry.interior_obstacles(template):
		grown.append(obstacle.grow(BODY_RADIUS))

	var walkable: PackedByteArray = PackedByteArray()
	walkable.resize(columns * rows)
	for row in rows:
		for column in columns:
			var point: Vector2 = _centre(column, row)
			var free: bool = open.has_point(point)
			if free:
				for obstacle in grown:
					if obstacle.has_point(point):
						free = false
						break
			walkable[row * columns + column] = 1 if free else 0
	return walkable


## Just inside each doorway the template allows, where a body steps in from the
## passage.
static func _doorways(template: RoomDefinition, config: FloorConfig) -> Array[Vector2]:
	var size: Vector2 = Vector2(config.cell_size)
	var inside: float = float(config.wall_thickness) + BODY_RADIUS + STEP
	var points: Array[Vector2] = []
	if RoomSide.has(template.allowed_doors, RoomSide.Side.NORTH):
		points.append(Vector2(size.x * 0.5, inside))
	if RoomSide.has(template.allowed_doors, RoomSide.Side.SOUTH):
		points.append(Vector2(size.x * 0.5, size.y - inside))
	if RoomSide.has(template.allowed_doors, RoomSide.Side.WEST):
		points.append(Vector2(inside, size.y * 0.5))
	if RoomSide.has(template.allowed_doors, RoomSide.Side.EAST):
		points.append(Vector2(size.x - inside, size.y * 0.5))
	return points


static func _nearest_walkable(
	point: Vector2, walkable: PackedByteArray, columns: int, rows: int
) -> int:
	var best: int = -1
	var best_distance: float = SNAP
	var centre: Vector2i = Vector2i(floori(point.x / STEP), floori(point.y / STEP))
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var column: int = centre.x + dx
			var row: int = centre.y + dy
			if column < 0 or row < 0 or column >= columns or row >= rows:
				continue
			var index: int = row * columns + column
			if walkable[index] == 0:
				continue
			var distance: float = point.distance_to(_centre(column, row))
			if distance <= best_distance:
				best_distance = distance
				best = index
	return best


static func _flood(
	walkable: PackedByteArray, columns: int, rows: int, start: int
) -> PackedByteArray:
	var reached: PackedByteArray = PackedByteArray()
	reached.resize(walkable.size())
	var queue: PackedInt32Array = PackedInt32Array([start])
	reached[start] = 1
	var head: int = 0
	while head < queue.size():
		var index: int = queue[head]
		head += 1
		var column: int = index % columns
		var row: int = index / columns
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next_column: int = column + offset.x
			var next_row: int = row + offset.y
			if next_column < 0 or next_row < 0 or next_column >= columns or next_row >= rows:
				continue
			var next: int = next_row * columns + next_column
			if walkable[next] == 1 and reached[next] == 0:
				reached[next] = 1
				queue.append(next)
	return reached


static func _centre(column: int, row: int) -> Vector2:
	return Vector2((float(column) + 0.5) * STEP, (float(row) + 0.5) * STEP)
