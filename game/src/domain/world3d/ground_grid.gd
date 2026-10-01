class_name GroundGrid
extends RefCounted
## What the ground is, tile by tile: floor, a pit, a bridge over one, stairs down, or wall.
##
## Laid the way [TileLayout] and [FloorMap] lay them, so the 3D ground agrees with both
## about every tile. A tile is whatever the rectangle holding its centre is: a pit is a
## pit even inside a room's floor, a bridge is a bridge even over a pit, and a wall is a
## wall whatever it overlaps. Unlike the map, a bridge is kept apart from floor, because
## it is drawn as planks over a drop rather than as stone, and so are stairs, which open
## a well of steps in the ground.

enum Kind { NONE, FLOOR, PIT, BRIDGE, WALL, STAIRS }

var _tile: int = 32
var _origin: Vector2i = Vector2i.ZERO
var _size: Vector2i = Vector2i.ZERO
var _kinds: PackedByteArray = PackedByteArray()


func _init(shape: FloorShape = null) -> void:
	if shape == null:
		return
	_tile = shape.tile_size
	var bounds: Rect2 = shape.get_bounds()
	if not bounds.has_area():
		return
	_origin = Vector2i(floori(bounds.position.x / _tile), floori(bounds.position.y / _tile))
	var end: Vector2i = Vector2i(ceili(bounds.end.x / _tile), ceili(bounds.end.y / _tile))
	_size = end - _origin
	_kinds.resize(_size.x * _size.y)

	# Lowest precedence first, so each later pass overwrites what it outranks.
	_fill(shape.floors, Kind.FLOOR)
	_fill(shape.pits, Kind.PIT)
	_fill(shape.bridges, Kind.BRIDGE)
	_fill(shape.stairs, Kind.STAIRS)
	_fill(shape.walls, Kind.WALL)


## Edge length of a tile, in pixels.
func get_tile_size() -> int:
	return _tile


## The tiles the grid covers, in tile coordinates.
func get_bounds() -> Rect2i:
	return Rect2i(_origin, _size)


## What [param tile] is, or [constant Kind.NONE] off the grid.
func kind_at(tile: Vector2i) -> Kind:
	var local: Vector2i = tile - _origin
	if local.x < 0 or local.y < 0 or local.x >= _size.x or local.y >= _size.y:
		return Kind.NONE
	return _kinds[local.y * _size.x + local.x] as Kind


## The tile holding [param world_position], in pixels.
func tile_at(world_position: Vector2) -> Vector2i:
	return Vector2i(floori(world_position.x / _tile), floori(world_position.y / _tile))


## The rectangle [param tile] covers, in pixels.
func rect_of(tile: Vector2i) -> Rect2:
	return Rect2(Vector2(tile * _tile), Vector2(_tile, _tile))


## Runs of neighbouring tiles of [param kind] along each row, as rectangles in pixels.
##
## A room's floor comes out as a few dozen rectangles rather than hundreds of tiles,
## which is the difference between a mesh with a few hundred triangles and one with
## tens of thousands.
func runs_of(kind: Kind) -> Array[Rect2]:
	var runs: Array[Rect2] = []
	for y in _size.y:
		var start: int = -1
		for x in _size.x + 1:
			var inside: bool = x < _size.x and _kinds[y * _size.x + x] == kind
			if inside and start == -1:
				start = x
			elif not inside and start != -1:
				var first: Vector2i = _origin + Vector2i(start, y)
				runs.append(Rect2(Vector2(first * _tile), Vector2((x - start) * _tile, _tile)))
				start = -1
	return runs


func _fill(rects: Array[Rect2], kind: Kind) -> void:
	var size: float = float(_tile)
	for rect in rects:
		var first: Vector2i = Vector2i(
			floori(rect.position.x / size), floori(rect.position.y / size)
		)
		var last: Vector2i = Vector2i(ceili(rect.end.x / size), ceili(rect.end.y / size))
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				var centre: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * size
				if not rect.has_point(centre):
					continue
				var local: Vector2i = Vector2i(x, y) - _origin
				if local.x < 0 or local.y < 0 or local.x >= _size.x or local.y >= _size.y:
					continue
				_kinds[local.y * _size.x + local.x] = kind
