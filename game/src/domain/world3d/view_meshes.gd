class_name ViewMeshes
extends RefCounted
## Meshes for the 3D picture of a floor, built from its rectangles.
##
## Every surface carries texture coordinates in metres, laid along the world rather than
## along each face: a top or a floor reads the plane's x and z, and an upright face reads
## along itself and up. A texture therefore runs on unbroken from one wall to the next,
## and brick courses stay level all the way round a room.
##
## Godot draws the clockwise side of a triangle as its front. Every face here is given
## by its corners as seen from in front of it, top left first and on round clockwise.

## Which way each upright face of a box looks.
const FACING: Array[Vector3] = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]


## Boxes rising [param height] metres from the floor, one for each of [param rects] in
## pixels on the plane: their sides as the mesh's first surface and their tops as its
## second, so the two can be finished differently.
##
## A box has no underside, which nothing could ever see. Faces pressed against another
## box are kept: they are inside the stone, and hidden there.
static func walls(rects: Array[Rect2], height: float) -> ArrayMesh:
	var sides: SurfaceTool = _begin()
	var tops: SurfaceTool = _begin()
	for rect in rects:
		add_box(sides, WorldSpace.rect_metres(rect), 0.0, height, tops)
	var mesh: ArrayMesh = _finish(sides)
	if mesh.get_surface_count() == 0:
		return mesh
	tops.generate_tangents()
	tops.commit(mesh)
	return mesh


## One box from [param bottom] to [param top] metres over [param area], given in metres
## with the plane's y as its z, added to [param tool]; its top goes to [param lid]
## instead when one is given.
static func add_box(
	tool: SurfaceTool, area: Rect2, bottom: float, top: float, lid: SurfaceTool = null
) -> void:
	var x0: float = area.position.x
	var z0: float = area.position.y
	var x1: float = area.end.x
	var z1: float = area.end.y

	# The top, seen from above with north up the screen.
	_quad(
		lid if lid != null else tool,
		[
			Vector3(x0, top, z0),
			Vector3(x1, top, z0),
			Vector3(x1, top, z1),
			Vector3(x0, top, z1),
		],
		Vector3.UP
	)
	add_upright(tool, Vector3(x0, 0.0, z1), Vector3(x1, 0.0, z1), bottom, top)
	add_upright(tool, Vector3(x1, 0.0, z0), Vector3(x0, 0.0, z0), bottom, top)
	add_upright(tool, Vector3(x1, 0.0, z1), Vector3(x1, 0.0, z0), bottom, top)
	add_upright(tool, Vector3(x0, 0.0, z0), Vector3(x0, 0.0, z1), bottom, top)


## An upright face from [param bottom] to [param top] metres, running from [param left]
## to [param right] as seen from in front of it. Only their x and z are read.
static func add_upright(
	tool: SurfaceTool, left: Vector3, right: Vector3, bottom: float, top: float
) -> void:
	var along: Vector3 = Vector3(right.x - left.x, 0.0, right.z - left.z)
	if along.is_zero_approx():
		return
	# In front is to the right of walking from left to right, seen from above.
	var facing: Vector3 = Vector3(-along.z, 0.0, along.x).normalized()
	_quad(
		tool,
		[
			Vector3(left.x, top, left.z),
			Vector3(right.x, top, right.z),
			Vector3(right.x, bottom, right.z),
			Vector3(left.x, bottom, left.z),
		],
		facing
	)


## Slabs from [param bottom] to [param top] metres, one over each of [param rects] in
## pixels, all one surface: the planks of a bridge.
static func slabs(rects: Array[Rect2], bottom: float, top: float) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	for rect in rects:
		add_box(tool, WorldSpace.rect_metres(rect), bottom, top)
	return _finish(tool)


## Level ground at [param level] metres, one quad for each of [param runs] in pixels.
static func ground(runs: Array[Rect2], level: float = 0.0) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	for run in runs:
		add_level(tool, WorldSpace.rect_metres(run), level)
	return _finish(tool)


## A level quad over [param area], in metres with the plane's y as its z, facing up.
static func add_level(tool: SurfaceTool, area: Rect2, level: float) -> void:
	_quad(
		tool,
		[
			Vector3(area.position.x, level, area.position.y),
			Vector3(area.end.x, level, area.position.y),
			Vector3(area.end.x, level, area.end.y),
			Vector3(area.position.x, level, area.end.y),
		],
		Vector3.UP
	)


## The drop into every pit on [param grid] within [param tiles]: sheer sides wherever a pit
## meets anything that is not pit, down to [param depth] metres, and a floor at the bottom.
##
## A bridge counts as pit here. It is planks over the same drop, and the chasm runs on
## beneath it.
static func pits(grid: GroundGrid, tiles: Rect2i, depth: float) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	var metre: float = WorldSpace.metres(float(grid.get_tile_size()))
	var steps: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for y in range(tiles.position.y, tiles.end.y):
		for x in range(tiles.position.x, tiles.end.x):
			var tile: Vector2i = Vector2i(x, y)
			if not is_drop(grid.kind_at(tile)):
				continue
			var corner: Vector2 = Vector2(tile) * metre
			add_level(tool, Rect2(corner, Vector2(metre, metre)), -depth)
			for step in steps:
				if is_drop(grid.kind_at(tile + step)):
					continue
				_add_pit_side(tool, corner, metre, step, depth)
	return _finish(tool)


## Whether a tile of [param kind] opens onto the drop below.
static func is_drop(kind: GroundGrid.Kind) -> bool:
	return kind == GroundGrid.Kind.PIT or kind == GroundGrid.Kind.BRIDGE


## The side of the pit tile at [param corner] that meets solid ground towards
## [param step], facing back into the pit.
static func _add_pit_side(
	tool: SurfaceTool, corner: Vector2, metre: float, step: Vector2i, depth: float
) -> void:
	var x0: float = corner.x
	var z0: float = corner.y
	var x1: float = corner.x + metre
	var z1: float = corner.y + metre
	match step:
		Vector2i.UP:
			add_upright(tool, Vector3(x0, 0.0, z0), Vector3(x1, 0.0, z0), -depth, 0.0)
		Vector2i.DOWN:
			add_upright(tool, Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1), -depth, 0.0)
		Vector2i.LEFT:
			add_upright(tool, Vector3(x0, 0.0, z1), Vector3(x0, 0.0, z0), -depth, 0.0)
		_:
			add_upright(tool, Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), -depth, 0.0)


static func _begin() -> SurfaceTool:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


## The mesh [param tool] holds, with the tangents normal mapping needs, or an empty mesh
## when nothing was added.
static func _finish(tool: SurfaceTool) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var arrays: Array = tool.commit_to_arrays()
	if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
		return mesh
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty():
		return mesh
	tool.generate_tangents()
	tool.commit(mesh)
	return mesh


## Two triangles over [param corners], clockwise from in front, all facing [param normal],
## with texture coordinates in metres along the world.
static func _quad(tool: SurfaceTool, corners: Array[Vector3], normal: Vector3) -> void:
	var uvs: Array[Vector2] = []
	for corner in corners:
		uvs.append(uv_of(corner, normal))
	for index in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(normal)
		tool.set_uv(uvs[index])
		tool.add_vertex(corners[index])


## Where [param point] falls on a texture laid along the world, for a surface facing
## [param normal]: across the plane for anything level, and along the face and up for
## anything upright, reading left to right as seen from in front.
static func uv_of(point: Vector3, normal: Vector3) -> Vector2:
	if absf(normal.y) > 0.5:
		return Vector2(point.x, point.z)
	# Right, as seen from in front: a south face is read eastwards, a north face westwards.
	var right: Vector3 = Vector3(normal.z, 0.0, -normal.x)
	return Vector2(point.x * right.x + point.z * right.z, -point.y)
