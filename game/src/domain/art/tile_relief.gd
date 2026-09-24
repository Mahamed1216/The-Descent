class_name TileRelief
extends RefCounted
## Which way every pixel of the catacomb tileset faces, for the lights to read.
##
## Worked out from the painted atlas and [TilePainter]'s own layout, so it follows the
## tiles rather than being painted beside them: repaint a wall and its relief comes
## with it. See [Relief] for why a flat painted tile needs one at all.
##
## Each kind of tile says where its joints are and how its stones stand:
##
## - **Floor slabs** have their mortar along their right and bottom edges, and borrow
##   the next slab's for the other two, so every slab is bevelled on all four sides. The
##   joint is found by position, not by colour, because a worn slab is painted in the
##   same dark as mortar.
## - **Wall faces** are coursed brick standing upright, so their relief is turned to
##   face south, towards the room in front of them. The lip of cap stones along the top
##   of an upper face is seen from above and is not turned.
## - **Wall tops** are dressed blocks seen from above.
## - **Pit lips** are the far wall of a hole, and face the viewer like a wall does.
## - **Planks** are boards with seams between them.
##
## Edge lines, the depths of a pit and floor stains are left flat. Blood lies flat on
## the stone, and a pit is black whichever way it faces.

## How far a wall face is turned from facing out of the screen towards facing down it.
##
## A wall is drawn in three quarter view, seen from above and in front at once, so it is
## neither the floor's straight up nor fully upright. Half way lights a face strongly
## from a fire in the room before it and not at all from one behind it, and leaves the
## tops of its bricks catching light from above.
const FACE_TILT: float = deg_to_rad(45.0)

## Rows at the top of an upper wall face that are the lip of cap stones, seen from above.
## Matches [method TilePainter._paint_face_upper]: blocks seventeen rows deep.
const CAP_LIP_ROWS: int = 17

## Rows of a pit lip that are the fall into it rather than the floor's edge or the dark.
const PIT_FALL: Vector2i = Vector2i(2, 20)

## Anything painted darker than this on a wall is a joint: the gap between stones and the
## black where the wall meets the floor.
const WALL_JOINT: float = 0.10

## Anything painted darker than this on a bridge is a seam between boards.
const PLANK_SEAM: float = 0.20

## How each floor slab leans, in pixels of rise per pixel across it, one per variant in
## [TilePainter]'s order.
##
## No two flagstones in an old floor were laid quite level. A lean of a few hundredths
## is a pixel or two across a slab, which nobody sees as a slope, but a torch at the far
## side of a room catches one slab a little brighter than the next, and the floor stops
## reading as one sheet stamped with a grid.
const SLAB_LEAN: Array[Vector2] = [
	Vector2(0.0, 0.0),
	Vector2(0.05, -0.03),
	Vector2(-0.04, 0.03),
	Vector2(0.03, 0.05),
	Vector2(-0.05, -0.04),
	Vector2(0.02, -0.06),
	Vector2(-0.03, 0.0),
	Vector2(0.0, 0.05),
]


## The normal map for [param atlas], a tileset laid out as [TilePainter] paints it.
static func paint(atlas: Image) -> Image:
	var map: Image = Image.create(atlas.get_width(), atlas.get_height(), false, Image.FORMAT_RGBA8)
	map.fill(Relief.FLAT)

	for variant in TilePainter.FLOOR_VARIANTS:
		_floor(atlas, map, TilePainter.floor_coords(variant))
	for variant in TilePainter.WALL_VARIANTS:
		_wall_face(atlas, map, TilePainter.face_lower_coords(variant), 0)
		_wall_face(atlas, map, TilePainter.face_upper_coords(variant), CAP_LIP_ROWS)
		_wall_top(atlas, map, TilePainter.cap_coords(variant))
	_pit_lip(map, TilePainter.pit_lip_coords())
	for rail in 3:
		_planks(atlas, map, TilePainter.plank_coords(true, rail))
		_planks(atlas, map, TilePainter.plank_coords(false, rail))
	return map


## A slab: mortar along its right and bottom edges, and the neighbours' along the others.
static func _floor(atlas: Image, map: Image, coords: Vector2i) -> void:
	var area: Rect2i = _area(coords)
	var tile: Image = atlas.get_region(area)
	var joints: PackedByteArray = PackedByteArray()
	joints.resize(TilePainter.TILE * TilePainter.TILE)
	for y in TilePainter.TILE:
		for x in TilePainter.TILE:
			var mortar: bool = x == TilePainter.TILE - 1 or y == TilePainter.TILE - 1
			joints[y * TilePainter.TILE + x] = 1 if mortar else 0

	var heights: PackedFloat32Array = Relief.surface_heights(tile, joints, 3.0, 2.0, 1.0)
	var lean: Vector2 = SLAB_LEAN[coords.x % SLAB_LEAN.size()]
	var middle: float = float(TilePainter.TILE - 1) * 0.5
	for y in TilePainter.TILE:
		for x in TilePainter.TILE:
			var index: int = y * TilePainter.TILE + x
			if joints[index] == 0:
				heights[index] += (float(x) - middle) * lean.x + (float(y) - middle) * lean.y
	Relief.write(map, area, Relief.normals_of(heights, area.size, true))


## Coursed brick, standing upright and facing the room; the top [param lip_rows] rows
## are cap stones seen from above.
static func _wall_face(atlas: Image, map: Image, coords: Vector2i, lip_rows: int) -> void:
	var area: Rect2i = _area(coords)
	var tile: Image = atlas.get_region(area)
	var joints: PackedByteArray = Relief.joints_darker_than(tile, WALL_JOINT)
	# Bricks run on across the tile's sides into the next face along, but not over its
	# top and bottom, where the next tile is a different part of the wall.
	var heights: PackedFloat32Array = Relief.surface_heights(
		tile, joints, 2.0, 1.5, 0.8, Vector2i(1, 0)
	)
	var normals: PackedVector3Array = _normals_wrapping_across(heights, area.size)
	for y in range(lip_rows, area.size.y):
		for x in area.size.x:
			var index: int = y * area.size.x + x
			normals[index] = Relief.tilt_south(normals[index], FACE_TILT)
	Relief.write(map, area, normals)


## Dressed blocks on top of a wall, seen from above.
##
## Sunk only a little where painted dark. A block's top edge is painted in a lighter
## stone for the light it catches, and read as height that lighter edge would stand
## proud of the block and flatten the bevel it was painted to show.
static func _wall_top(atlas: Image, map: Image, coords: Vector2i) -> void:
	var area: Rect2i = _area(coords)
	var tile: Image = atlas.get_region(area)
	var joints: PackedByteArray = Relief.joints_darker_than(tile, WALL_JOINT)
	var heights: PackedFloat32Array = Relief.surface_heights(tile, joints, 2.0, 1.5, 0.3)
	Relief.write(map, area, Relief.normals_of(heights, area.size, true))


## The broken edge of a pit and the fall below it, which face the viewer like a wall.
static func _pit_lip(map: Image, coords: Vector2i) -> void:
	var area: Rect2i = _area(coords)
	var fall: Color = Relief.encode(Relief.tilt_south(Vector3(0.0, 0.0, 1.0), FACE_TILT))
	for y in range(PIT_FALL.x, PIT_FALL.y):
		for x in area.size.x:
			map.set_pixel(area.position.x + x, area.position.y + y, fall)


## Boards laid across a chasm, with seams between them and a rope rail on an edge.
static func _planks(atlas: Image, map: Image, coords: Vector2i) -> void:
	var area: Rect2i = _area(coords)
	var tile: Image = atlas.get_region(area)
	var joints: PackedByteArray = Relief.joints_darker_than(tile, PLANK_SEAM)
	var heights: PackedFloat32Array = Relief.surface_heights(tile, joints, 1.5, 1.0, 0.6)
	Relief.write(map, area, Relief.normals_of(heights, area.size, true))


## Normals for a field that wraps across its sides but not over its top and bottom.
static func _normals_wrapping_across(
	heights: PackedFloat32Array, size: Vector2i
) -> PackedVector3Array:
	# Three copies side by side make the sides wrap; the middle copy is the answer, and
	# its top and bottom edges carry on at their own height as an unwrapped field does.
	var wide: PackedFloat32Array = PackedFloat32Array()
	wide.resize(size.x * 3 * size.y)
	for y in size.y:
		for copy in 3:
			for x in size.x:
				wide[y * size.x * 3 + copy * size.x + x] = heights[y * size.x + x]
	var normals: PackedVector3Array = Relief.normals_of(wide, Vector2i(size.x * 3, size.y))
	var middle: PackedVector3Array = PackedVector3Array()
	middle.resize(size.x * size.y)
	for y in size.y:
		for x in size.x:
			middle[y * size.x + x] = normals[y * size.x * 3 + size.x + x]
	return middle


static func _area(coords: Vector2i) -> Rect2i:
	return Rect2i(coords * TilePainter.TILE, Vector2i(TilePainter.TILE, TilePainter.TILE))
