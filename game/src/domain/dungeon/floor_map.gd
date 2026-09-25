class_name FloorMap
extends RefCounted
## The shape of a floor, tile by tile, for a map of the parts a player has seen.
##
## The design bible says no perfect minimap exists, and the architecture allows a
## floor walked through to come back only as architectural memory, never with
## creatures, players, loot or traps in it. So the map is built from two things and
## nothing else: the floor's walls and open ground, from the same rectangles that
## give it collision, light and sight, and the [ExploredMap] of cells the player has
## actually seen. Neither holds a single entity, so there is nothing live in the map
## to leak.
##
## A tile is shown once it has been seen, and a wall once the ground beside it has
## been, since a wall is seen by looking at it from the room it faces. Everything
## else is left out, which is what makes the map start blank.

## What a tile is, as far as a map cares.
enum Kind { NONE, FLOOR, WALL, PIT }

var _tile: int = 32
var _origin: Vector2i = Vector2i.ZERO
var _size: Vector2i = Vector2i.ZERO
var _kinds: PackedByteArray = PackedByteArray()


## A map of [param walls], [param floors], [param pits] and [param bridges], in world
## pixels, cut into tiles [param tile] pixels across.
##
## A tile is whatever the rectangle holding its centre is. A wall is a wall even
## where a floor rectangle overlaps it, a pit is a pit even inside a room's floor,
## and a bridge is ground even over a pit, as [TileLayout] lays them.
func _init(
	walls: Array[Rect2] = [],
	floors: Array[Rect2] = [],
	pits: Array[Rect2] = [],
	bridges: Array[Rect2] = [],
	tile: int = 32
) -> void:
	_tile = maxi(1, tile)
	var everything: Array[Rect2] = []
	everything.append_array(walls)
	everything.append_array(floors)
	everything.append_array(pits)
	everything.append_array(bridges)
	if everything.is_empty():
		return

	var bounds: Rect2 = everything[0]
	for rect in everything:
		bounds = bounds.merge(rect)
	_origin = Vector2i(floori(bounds.position.x / _tile), floori(bounds.position.y / _tile))
	var end: Vector2i = Vector2i(ceili(bounds.end.x / _tile), ceili(bounds.end.y / _tile))
	_size = end - _origin
	_kinds.resize(_size.x * _size.y)

	# Lowest precedence first, so each later pass overwrites what it outranks.
	_fill(floors, Kind.FLOOR)
	_fill(pits, Kind.PIT)
	_fill(bridges, Kind.FLOOR)
	_fill(walls, Kind.WALL)


## Edge length of a tile, in pixels.
func get_tile_size() -> int:
	return _tile


## The tiles the floor covers.
func get_bounds() -> Rect2i:
	return Rect2i(_origin, _size)


## What [param tile] is.
func kind_at(tile: Vector2i) -> Kind:
	var local: Vector2i = tile - _origin
	if local.x < 0 or local.y < 0 or local.x >= _size.x or local.y >= _size.y:
		return Kind.NONE
	return _kinds[local.y * _size.x + local.x] as Kind


## The tile holding [param world_position].
func tile_at(world_position: Vector2) -> Vector2i:
	return Vector2i(floori(world_position.x / _tile), floori(world_position.y / _tile))


## Every tile the player may be shown, and what it is.
##
## Ground and pits the player has seen, and walls that border ground they have
## seen. A tile nobody saw is not in it, whatever it is.
func remembered(explored: ExploredMap) -> Dictionary:
	var seen: Dictionary = {}
	if explored != null:
		remember_cells(explored.cells_since(0), explored.get_cell_size(), seen)
	return seen


## Adds what [param cells] of memory show to [param known], a map from tile to
## [enum Kind], and returns the tiles that were new to it.
##
## For a map that grows as the player walks: handed only the cells seen since it
## last looked, it does the work for those and no more, rather than going over the
## whole floor every time a step reveals one more tile. [param cell_size] is the
## memory's cell edge, in pixels.
func remember_cells(cells: Array[Vector2i], cell_size: int, known: Dictionary) -> Array[Vector2i]:
	var added: Array[Vector2i] = []
	var memory: float = float(maxi(1, cell_size))
	for cell in cells:
		var area: Rect2 = Rect2(Vector2(cell) * memory, Vector2(memory, memory))
		var first: Vector2i = tile_at(area.position)
		var last: Vector2i = Vector2i(ceili(area.end.x / _tile) - 1, ceili(area.end.y / _tile) - 1)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var tile: Vector2i = Vector2i(x, y)
				var kind: Kind = kind_at(tile)
				if (kind != Kind.FLOOR and kind != Kind.PIT) or known.has(tile):
					continue
				known[tile] = kind
				added.append(tile)
				# The walls round seen ground were seen from it.
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						var beside: Vector2i = tile + Vector2i(dx, dy)
						if not known.has(beside) and kind_at(beside) == Kind.WALL:
							known[beside] = Kind.WALL
							added.append(beside)
	return added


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
				_kinds[local.y * _size.x + local.x] = kind
