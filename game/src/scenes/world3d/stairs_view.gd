class_name StairsView
extends Node3D
## The stairs down, as a well in the floor: stone steps falling away northwards into the
## dark, walled on three sides.
##
## To the rules the stairs are walkable ground with a prompt on it, and a delver can walk
## out onto them. So the steps are also a height: whoever stands on the stairs is drawn
## standing on the step under their feet, and the light in their hand goes down with
## them; see [method ground_at].

## How many steps there are, and how far each drops, in metres. The last tread is a
## landing at the bottom, past which the well is dark.
const STEPS: int = 7
const RISE: float = 0.3

## How far below the landing the well's walls reach, so no edge shows under it.
const FOOTING: float = 0.4

## The well, in metres on the plane: x across, y from its northern end to its southern.
var _well: Rect2 = Rect2()
var _tread: float = 0.0


## Builds the well over the tiles [param grid] marks as stairs within [param footprint],
## in pixels on the plane.
func build(footprint: Rect2, grid: GroundGrid) -> void:
	name = "Stairs"
	var tiles: Rect2 = Rect2()
	var found: bool = false
	var first: Vector2i = grid.tile_at(footprint.position)
	var last: Vector2i = grid.tile_at(footprint.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if grid.kind_at(Vector2i(x, y)) != GroundGrid.Kind.STAIRS:
				continue
			var rect: Rect2 = grid.rect_of(Vector2i(x, y))
			tiles = rect if not found else tiles.merge(rect)
			found = true
	if not found:
		return
	_well = WorldSpace.rect_metres(tiles)
	_tread = _well.size.y / float(STEPS + 1)

	var steps: SurfaceTool = SurfaceTool.new()
	steps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bottom: float = -RISE * float(STEPS + 1) - FOOTING
	for index in STEPS + 1:
		var south: float = _well.end.y - _tread * float(index)
		var tread: Rect2 = Rect2(_well.position.x, south - _tread, _well.size.x, _tread)
		ViewMeshes.add_box(steps, tread, bottom, -RISE * float(index + 1))
	_add(steps, "Steps", &"flagstone")

	var sides: SurfaceTool = SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0: float = _well.position.x
	var x1: float = _well.end.x
	var north: float = _well.position.y
	var south_edge: float = _well.end.y
	# Each wall of the well faces into it, given left to right as seen from inside.
	ViewMeshes.add_upright(
		sides, Vector3(x0, 0.0, south_edge), Vector3(x0, 0.0, north), bottom, 0.0
	)
	ViewMeshes.add_upright(
		sides, Vector3(x1, 0.0, north), Vector3(x1, 0.0, south_edge), bottom, 0.0
	)
	ViewMeshes.add_upright(sides, Vector3(x0, 0.0, north), Vector3(x1, 0.0, north), bottom, 0.0)
	# The lip of the floor above the first step.
	ViewMeshes.add_upright(
		sides, Vector3(x1, 0.0, south_edge), Vector3(x0, 0.0, south_edge), -RISE, 0.0
	)
	_add(sides, "Well", &"wall")


## How high the ground is under [param point], in pixels on the plane: the step under it
## on the stairs, and the floor everywhere else.
func ground_at(point: Vector2) -> float:
	if _tread <= 0.0:
		return 0.0
	var at: Vector2 = point / WorldSpace.PIXELS_PER_METRE
	if not _well.has_point(at):
		return 0.0
	var step: int = clampi(floori((_well.end.y - at.y) / _tread), 0, STEPS)
	return -RISE * float(step + 1)


## The well, in metres on the plane.
func get_well() -> Rect2:
	return _well


func _add(tool: SurfaceTool, part: String, kind: StringName) -> void:
	tool.generate_tangents()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = part
	node.mesh = tool.commit()
	node.material_override = WorldMaterials.surface(kind)
	add_child(node)
