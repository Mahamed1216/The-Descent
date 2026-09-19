class_name TileLayout
extends RefCounted
## Which painted tile goes in each cell of a floor, worked out from its geometry.
##
## Pure data: the rectangles that already decide collision, light and sight go in,
## and cells with atlas coordinates come out. Nothing here builds a node, so the one
## rule that keeps the art honest can be asserted directly: a wall tile is only ever
## placed inside a wall rectangle, and a floor tile never is. What is drawn as wall
## and what blocks sight stay the same shape.
##
## A wall is seen in three quarter view. A wall cell with open floor directly below
## it shows the lower half of a brick face; one with a wall below that and open floor
## below that shows the upper half, with its cap lip; every other wall cell shows the
## blocks on top of a wall. A 32 pixel wall facing a room is therefore two tiles of
## face, and the tops of side walls, back walls and the far side of every wall are
## caps.

## What stains a floor. Blood and grime are what the catacombs are; the Plague
## Warrens run with alchemical slime instead, with blood still under it.
enum Stains { BLOOD_AND_GRIME, SLIME_AND_BLOOD }


## The tiles for one floor, by layer. Every dictionary maps a cell to atlas
## coordinates in the tileset [TilePainter] paints.
class Layout:
	extends RefCounted

	var floor: Dictionary = {}
	var faces: Dictionary = {}
	var tops: Dictionary = {}
	var edges: Dictionary = {}
	var pits: Dictionary = {}
	var bridges: Dictionary = {}
	var decals: Dictionary = {}


## Floor to stain, how heavily from none to one, and with what.
class DecalArea:
	extends RefCounted

	var rect: Rect2
	var density: float
	var stains: Stains

	func _init(area: Rect2, amount: float, kind: Stains = Stains.BLOOD_AND_GRIME) -> void:
		rect = area
		density = amount
		stains = kind


## Lays tiles over [param walls], [param floors], [param pits] and
## [param bridges], in world pixels.
##
## [param seed_value] picks the variant in each cell, so the same floor always
## wears the same slabs, bricks and stains. [param tile] is the tile edge in pixels.
##
## A pit is open space, so a wall above one still shows its face, but it is not
## floor: no slab is laid in it and no stain lands on it. A bridge is floor over a
## chasm: planks rather than slabs, railed along its outer edges, and unstained.
static func build(
	walls: Array[Rect2],
	floors: Array[Rect2],
	seed_value: int,
	tile: int = TilePainter.TILE,
	pits: Array[Rect2] = [],
	decal_areas: Array[DecalArea] = [],
	bridges: Array[Rect2] = []
) -> Layout:
	var wall_cells: Dictionary = _cells_in(walls, tile)
	var bridge_cells: Dictionary = _plank_cells(bridges, tile, wall_cells)
	var pit_cells: Dictionary = {}
	for cell: Vector2i in _cells_in(pits, tile).keys():
		if not wall_cells.has(cell) and not bridge_cells.has(cell):
			pit_cells[cell] = true
	var open_cells: Dictionary = {}
	for cell: Vector2i in _cells_in(floors, tile).keys():
		if not wall_cells.has(cell):
			open_cells[cell] = true

	var layout: Layout = Layout.new()
	for cell: Vector2i in open_cells.keys():
		if bridge_cells.has(cell):
			layout.bridges[cell] = bridge_cells[cell]
		elif pit_cells.has(cell):
			var lip: bool = not pit_cells.has(cell + Vector2i.UP)
			layout.pits[cell] = TilePainter.pit_lip_coords() if lip else TilePainter.pit_coords()
		else:
			layout.floor[cell] = TilePainter.floor_coords(floor_variant(seed_value, cell))

	_stain(layout, decal_areas, seed_value, tile)

	for cell: Vector2i in wall_cells.keys():
		var variant: int = _hash(seed_value, cell)
		var below: Vector2i = cell + Vector2i.DOWN
		if open_cells.has(below):
			layout.faces[cell] = TilePainter.face_lower_coords(variant)
		elif wall_cells.has(below) and open_cells.has(below + Vector2i.DOWN):
			layout.faces[cell] = TilePainter.face_upper_coords(variant)
		else:
			layout.tops[cell] = TilePainter.cap_coords(variant)

		var mask: int = edge_mask(cell, open_cells)
		if mask != 0:
			layout.edges[cell] = TilePainter.edge_coords(mask)

	return layout


## Which plank each bridge cell gets, railed on the bridge's two outer edges.
##
## The long axis is the way a body walks across, so the boards are laid across it
## and the rails run down the sides that face the chasm.
static func _plank_cells(bridges: Array[Rect2], tile: int, wall_cells: Dictionary) -> Dictionary:
	var planks: Dictionary = {}
	for bridge in bridges:
		var east_west: bool = bridge.size.x >= bridge.size.y
		var first: int = floori(
			(bridge.position.y if east_west else bridge.position.x) / float(tile)
		)
		var last: int = ceili((bridge.end.y if east_west else bridge.end.x) / float(tile)) - 1
		for cell: Vector2i in _cells_in([bridge], tile).keys():
			if wall_cells.has(cell):
				continue
			var line: int = cell.y if east_west else cell.x
			var rail: int = TilePainter.PLANK_PLAIN
			if line == first:
				rail = TilePainter.PLANK_RAIL_LOW
			elif line == last:
				rail = TilePainter.PLANK_RAIL_HIGH
			planks[cell] = TilePainter.plank_coords(east_west, rail)
	return planks


## Lays stains over the floor cells of each area, never on a pit, a bridge or a
## wall.
##
## Three to two, because the common one should read as what the floor is: blood in
## the catacombs, where people died, and slime in the warrens, where it runs.
static func _stain(
	layout: Layout, decal_areas: Array[DecalArea], seed_value: int, tile: int
) -> void:
	for area in decal_areas:
		if area == null or area.density <= 0.0:
			continue
		for cell: Vector2i in _cells_in([area.rect], tile).keys():
			if not layout.floor.has(cell):
				continue
			var roll: int = _hash(seed_value ^ 0x5EED_DECA1, cell)
			if float(roll % 1000) >= area.density * 1000.0:
				continue
			var common: bool = (roll / 1000) % 5 < 3
			var variant: int = roll / 5000
			if area.stains == Stains.SLIME_AND_BLOOD:
				layout.decals[cell] = (
					TilePainter.slime_coords(variant)
					if common
					else TilePainter.blood_coords(variant)
				)
			else:
				layout.decals[cell] = (
					TilePainter.blood_coords(variant)
					if common
					else TilePainter.grime_coords(variant)
				)


## Which slab a floor cell gets. Mostly plain: the references crack and stain a
## floor here and there, and a crack on every sixth slab reads as a pattern.
static func floor_variant(seed_value: int, cell: Vector2i) -> int:
	var roll: int = _hash(seed_value, cell) % 100
	if roll < 90:
		return roll % 5
	if roll < 94:
		return 6
	if roll < 97:
		return 7
	return 5


## Which sides of [param cell] open onto floor, as [constant TilePainter.OPEN_NORTH]
## and its siblings.
static func edge_mask(cell: Vector2i, open_cells: Dictionary) -> int:
	var mask: int = 0
	if open_cells.has(cell + Vector2i.UP):
		mask |= TilePainter.OPEN_NORTH
	if open_cells.has(cell + Vector2i.RIGHT):
		mask |= TilePainter.OPEN_EAST
	if open_cells.has(cell + Vector2i.DOWN):
		mask |= TilePainter.OPEN_SOUTH
	if open_cells.has(cell + Vector2i.LEFT):
		mask |= TilePainter.OPEN_WEST
	return mask


## Every cell whose centre lies inside one of [param rects].
##
## By centre rather than by any overlap, so geometry that is off the grid cannot
## claim a whole tile for a sliver of rectangle. Shipped templates are required to
## sit on the grid, so for them the two are the same.
static func _cells_in(rects: Array[Rect2], tile: int) -> Dictionary:
	var cells: Dictionary = {}
	var size: float = float(tile)
	for rect in rects:
		var first: Vector2i = Vector2i(
			floori(rect.position.x / size), floori(rect.position.y / size)
		)
		var last: Vector2i = Vector2i(ceili(rect.end.x / size), ceili(rect.end.y / size))
		for y in range(first.y, last.y):
			for x in range(first.x, last.x):
				var centre: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) * size
				if rect.has_point(centre):
					cells[Vector2i(x, y)] = true
	return cells


## Never negative. Masked rather than passed through [method @GlobalScope.absi],
## which leaves the most negative 64 bit value negative.
static func _hash(seed_value: int, cell: Vector2i) -> int:
	return DeterministicRng.fnv1a_64("%d:%d:%d" % [seed_value, cell.x, cell.y]) & 0x7FFFFFFFFFFFFFFF
