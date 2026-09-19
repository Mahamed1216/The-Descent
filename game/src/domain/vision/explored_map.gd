class_name ExploredMap
extends RefCounted
## Memory of where the actor has already been.
##
## Explored is not the same as visible. A room walked through an hour ago may be
## drawn as a dim architectural memory, but it must never show live enemies,
## players, loot or traps. That rule is enforced structurally rather than by
## discipline: this class stores nothing but cell coordinates, so there is no
## entity state in it to leak in the first place.
##
## Cells are stored sparsely, because a dungeon floor is mostly unvisited.

## Edge length of one memory cell, in pixels. Coarser than a tile on purpose:
## map memory is meant to be approximate, not a free survey of the floor.
const DEFAULT_CELL_SIZE: int = 64

var _cell_size: int
var _cells: Dictionary = {}


func _init(cell_size: int = DEFAULT_CELL_SIZE) -> void:
	_cell_size = maxi(1, cell_size)


## Edge length of one memory cell.
func get_cell_size() -> int:
	return _cell_size


## Number of cells recorded.
func get_explored_count() -> int:
	return _cells.size()


## Cell containing [param world_position].
func cell_at(world_position: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_position.x / float(_cell_size)), floori(world_position.y / float(_cell_size))
	)


## Centre of [param cell] in world space, for drawing.
func cell_centre(cell: Vector2i) -> Vector2:
	return Vector2(
		(float(cell.x) + 0.5) * float(_cell_size), (float(cell.y) + 0.5) * float(_cell_size)
	)


## Records the cell containing [param world_position].
func mark(world_position: Vector2) -> void:
	_cells[cell_at(world_position)] = true


## Records every cell whose centre falls inside [param polygon].
##
## Driven by the visibility polygon, so memory only ever grows where the actor
## genuinely had sight, never through a wall.
func mark_polygon(polygon: PackedVector2Array) -> void:
	if polygon.size() < 3:
		return

	var bounds: Rect2 = _polygon_bounds(polygon)
	var first: Vector2i = cell_at(bounds.position)
	var last: Vector2i = cell_at(bounds.position + bounds.size)
	var size: float = float(_cell_size)

	# One row of cell centres at a time: where the row crosses the polygon's edges,
	# with the same rule as [method VisibilityPolygon.contains], and every centre
	# between an even crossing and the next odd one is inside.
	# [method Geometry2D.is_point_in_polygon] was used per cell and miscounts when
	# its test line passes through a vertex, which marked cells behind walls.
	for y in range(first.y, last.y + 1):
		var row: float = (float(y) + 0.5) * size
		var crossings: PackedFloat64Array = _row_crossings(polygon, row)
		var index: int = 0
		while index + 1 < crossings.size():
			var from: int = ceili(crossings[index] / size - 0.5)
			var to: int = ceili(crossings[index + 1] / size - 0.5) - 1
			for x in range(from, to + 1):
				_cells[Vector2i(x, y)] = true
			index += 2


## Whether the cell containing [param world_position] has been seen.
func is_explored(world_position: Vector2) -> bool:
	return _cells.has(cell_at(world_position))


## Whether [param cell] has been seen.
func is_cell_explored(cell: Vector2i) -> bool:
	return _cells.has(cell)


## Every recorded cell, for the map renderer.
func get_cells() -> Array:
	return _cells.keys()


## Forgets everything. Used when a new run begins.
func clear() -> void:
	_cells.clear()


## Serialises to a save friendly dictionary.
func to_dictionary() -> Dictionary:
	var packed: PackedInt32Array = PackedInt32Array()
	for cell: Vector2i in _cells.keys():
		packed.append(cell.x)
		packed.append(cell.y)
	return {"cell_size": _cell_size, "cells": Array(packed)}


## Restores from [method to_dictionary]. Unknown or malformed data is ignored
## rather than guessed at.
func from_dictionary(data: Dictionary) -> void:
	clear()
	_cell_size = maxi(1, int(data.get("cell_size", DEFAULT_CELL_SIZE)))

	var raw: Array = data.get("cells", [])
	var index: int = 0
	while index + 1 < raw.size():
		_cells[Vector2i(int(raw[index]), int(raw[index + 1]))] = true
		index += 2


## Where the horizontal line at [param row] crosses [param polygon], left to right.
## Each edge counts as closed at one end and open at the other, so a line through
## a vertex crosses once and the list always has an even length.
func _row_crossings(polygon: PackedVector2Array, row: float) -> PackedFloat64Array:
	var crossings: PackedFloat64Array = PackedFloat64Array()
	var previous: Vector2 = polygon[polygon.size() - 1]
	for current in polygon:
		if (current.y > row) != (previous.y > row):
			crossings.append(
				current.x + (row - current.y) / (previous.y - current.y) * (previous.x - current.x)
			)
		previous = current
	crossings.sort()
	return crossings


func _polygon_bounds(polygon: PackedVector2Array) -> Rect2:
	var bounds: Rect2 = Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		bounds = bounds.expand(point)
	return bounds
