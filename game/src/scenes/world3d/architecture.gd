class_name Architecture
extends RefCounted
## Builds the stone of a floor in 3D: its walls, its ground, the pits in that ground and
## the bridges over them, from the same rectangles as its collision, light and sight.
##
## Cut into one piece per room's worth of floor, so the engine can leave out whatever is
## off screen, and a light only has to cast shadows from the stone near it.

## How tall a wall stands, in metres.
const WALL_HEIGHT: float = 3.0

## How far a pit drops, in metres.
const PIT_DEPTH: float = 4.0

## How thick the planks of a bridge are, in metres, and how far they stand proud of the
## floor, so their edge shows.
const BRIDGE_THICKNESS: float = 0.16
const BRIDGE_PROUD: float = 0.03

## The size of one piece, in pixels: a room's cell.
const PIECE: Vector2 = Vector2(768.0, 576.0)


## Builds [param shape] under [param parent], and returns the ground grid it laid.
static func build(shape: FloorShape, parent: Node3D) -> GroundGrid:
	var grid: GroundGrid = GroundGrid.new(shape)

	var walls: Dictionary = _pieces(shape.walls)
	for key: Vector2i in walls.keys():
		var rects: Array[Rect2] = []
		rects.assign(walls[key])
		var mesh: ArrayMesh = ViewMeshes.walls(rects, WALL_HEIGHT)
		var node: MeshInstance3D = _instance(mesh, "Walls%d_%d" % [key.x, key.y], parent)
		if node != null:
			node.set_surface_override_material(0, WorldMaterials.surface(&"wall"))
			node.set_surface_override_material(1, WorldMaterials.surface(&"wall_top"))

	var ground: Dictionary = _pieces(grid.runs_of(GroundGrid.Kind.FLOOR))
	for key: Vector2i in ground.keys():
		var runs: Array[Rect2] = []
		runs.assign(ground[key])
		var node: MeshInstance3D = _instance(
			ViewMeshes.ground(runs), "Ground%d_%d" % [key.x, key.y], parent
		)
		if node != null:
			node.material_override = WorldMaterials.surface(&"flagstone")

	var pit: MeshInstance3D = _instance(
		ViewMeshes.pits(grid, grid.get_bounds(), PIT_DEPTH), "Pits", parent
	)
	if pit != null:
		pit.material_override = WorldMaterials.surface(&"rock")

	var bridge: MeshInstance3D = _instance(
		ViewMeshes.slabs(
			grid.runs_of(GroundGrid.Kind.BRIDGE), BRIDGE_PROUD - BRIDGE_THICKNESS, BRIDGE_PROUD
		),
		"Bridges",
		parent
	)
	if bridge != null:
		bridge.material_override = WorldMaterials.surface(&"planks")
	return grid


## [param rects] sorted into pieces by where their centres fall.
static func _pieces(rects: Array[Rect2]) -> Dictionary:
	var pieces: Dictionary = {}
	for rect in rects:
		var centre: Vector2 = rect.get_center()
		var key: Vector2i = Vector2i(floori(centre.x / PIECE.x), floori(centre.y / PIECE.y))
		if not pieces.has(key):
			pieces[key] = []
		(pieces[key] as Array).append(rect)
	return pieces


## [param mesh] placed under [param parent] as [param node_name], or nothing for a mesh
## with nothing in it.
static func _instance(mesh: ArrayMesh, node_name: String, parent: Node3D) -> MeshInstance3D:
	if mesh.get_surface_count() == 0:
		return null
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	parent.add_child(node)
	return node
