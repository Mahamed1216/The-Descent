class_name WallGrid
extends RefCounted
## A floor's walls bucketed by where they are, so the walls near one point are found by
## looking in a few cells rather than by measuring every wall on the floor.
##
## A sight polygon and every light start by dropping the walls out of their reach, and on
## a floor of forty eight rooms that meant measuring nearly two thousand walls each time.
## Built once for as long as the walls stay as they are, which is until a door opens or
## shuts; after that a point's neighbourhood is a few cells, and the walls that are really
## within reach are still decided exactly, by [method Occlusion.cull_to_radius].

## Side of one cell, in pixels: a room's width, so a wall lands in a cell or two and the
## cells round a viewer are few.
const CELL: float = 128.0

var _segments: PackedVector2Array = PackedVector2Array()
var _cells: Dictionary = {}


## The walls of [param segments], bucketed.
static func of(segments: PackedVector2Array) -> WallGrid:
	var grid: WallGrid = WallGrid.new()
	grid._segments = segments
	for wall in segments.size() / 2:
		var a: Vector2 = segments[wall * 2]
		var b: Vector2 = segments[wall * 2 + 1]
		var first: Vector2i = _cell_of(Vector2(minf(a.x, b.x), minf(a.y, b.y)))
		var last: Vector2i = _cell_of(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)))
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell: Vector2i = Vector2i(x, y)
				if not grid._cells.has(cell):
					grid._cells[cell] = []
				# An Array rather than a packed one: a packed array is a value, so appending
				# through the dictionary would append to a copy.
				var list: Array = grid._cells[cell]
				list.append(wall)
	return grid


## Every wall within [param radius] of [param point], as consecutive pairs in the order the
## floor's list holds them: the walls in the cells the reach touches, then measured.
func near(point: Vector2, radius: float) -> PackedVector2Array:
	var first: Vector2i = _cell_of(point - Vector2(radius, radius))
	var last: Vector2i = _cell_of(point + Vector2(radius, radius))
	var marked: PackedByteArray = PackedByteArray()
	marked.resize(_segments.size() / 2)
	var found: PackedInt32Array = PackedInt32Array()
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for wall: int in _cells.get(Vector2i(x, y), []):
				if marked[wall] == 0:
					marked[wall] = 1
					found.append(wall)
	found.sort()
	var candidates: PackedVector2Array = PackedVector2Array()
	candidates.resize(found.size() * 2)
	for index in found.size():
		candidates[index * 2] = _segments[found[index] * 2]
		candidates[index * 2 + 1] = _segments[found[index] * 2 + 1]
	return Occlusion.cull_to_radius(point, candidates, radius)


static func _cell_of(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL).floor())
