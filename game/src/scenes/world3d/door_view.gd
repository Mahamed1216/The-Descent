class_name DoorView
extends Node3D
## A door of the 3D picture: two oak leaves bound in iron, hung in the passage under a
## stone lintel, that swing open when the game's [Door] opens and shut when it shuts.
##
## The leaves hang on the line between the two rooms' wall bands, where [Door] cuts its
## panel in half for light. Shut, the half facing the player is drawn and the far half
## stays black, exactly as the mask says. Open, they fold back against the jambs, which
## is the clear passage the sight sweep already reports.

## How tall the leaves are, and how thick, in metres.
const LEAF_HEIGHT: float = 2.55
const LEAF_THICKNESS: float = 0.18

## The gap left between the two leaves where they meet, in metres.
const MEETING_GAP: float = 0.02

## The iron bands across each leaf: how far up each one runs, and how tall it is.
const BANDS: Array[float] = [0.45, 1.95]
const BAND_HEIGHT: float = 0.12

## How deep the stone lintel over the passage is, in metres.
const LINTEL_DEPTH: float = 0.8

## How long a leaf takes to swing through a quarter turn.
const SWING_SECONDS: float = 0.28

var _door: Door = null
var _hinges: Array[Node3D] = []
var _lock: Node3D = null
var _openness: float = 0.0


## Hangs a door for [param door] and follows it from now on.
func watch(door: Door) -> void:
	_door = door
	name = "Door%d" % door.get_instance_id()
	position = WorldSpace.to_view(door.global_position)
	var across: bool = door.side == RoomSide.Side.NORTH or door.side == RoomSide.Side.SOUTH
	# Built for a door in a north or south wall, whose leaves run east to west, and turned
	# a quarter for one in a side wall.
	rotation = Vector3(0.0, 0.0 if across else PI * 0.5, 0.0)
	var span: float = WorldSpace.metres(door.panel.size.x if across else door.panel.size.y)
	_build(span)
	_openness = 0.0 if door.closed else 1.0
	_pose()


## The door this stands for.
func get_door() -> Door:
	return _door


func _process(delta: float) -> void:
	if _door == null or not is_instance_valid(_door):
		return
	var wanted: float = 0.0 if _door.closed else 1.0
	if not is_equal_approx(_openness, wanted):
		_openness = move_toward(_openness, wanted, delta / SWING_SECONDS)
		_pose()
	if _lock != null:
		_lock.visible = _door.closed and _door.locked


## Whether the leaves have finished swinging and stand where the door says: shut across
## the passage, or open against its sides.
func is_settled() -> bool:
	return _door != null and is_equal_approx(_openness, 0.0 if _door.closed else 1.0)


func _pose() -> void:
	var swing: float = _openness * PI * 0.5
	if _hinges.size() == 2:
		# Both leaves fold towards the same room, against the jambs either side.
		_hinges[0].rotation = Vector3(0.0, swing, 0.0)
		_hinges[1].rotation = Vector3(0.0, -swing, 0.0)


func _build(span: float) -> void:
	var half: float = span * 0.5
	var leaf_width: float = half - MEETING_GAP * 0.5
	for side in [-1.0, 1.0]:
		var hinge: Node3D = Node3D.new()
		hinge.name = "Hinge%s" % ("West" if side < 0.0 else "East")
		hinge.position = Vector3(side * half, 0.0, 0.0)
		add_child(hinge)
		_hinges.append(hinge)
		# The leaf runs from its hinge in towards the middle of the passage.
		var start: float = 0.0 if side < 0.0 else -leaf_width
		var body: Rect2 = Rect2(start, -LEAF_THICKNESS * 0.5, leaf_width, LEAF_THICKNESS)
		_add_box(hinge, "Leaf", body, 0.0, LEAF_HEIGHT, &"planks")
		for band in BANDS:
			_add_box(
				hinge,
				"Band",
				body.grow_individual(0.0, 0.012, 0.0, 0.012),
				band,
				band + BAND_HEIGHT,
				&"iron"
			)

	var lintel: Rect2 = Rect2(-half, -LINTEL_DEPTH * 0.5, span, LINTEL_DEPTH)
	_add_box(self, "Lintel", lintel, LEAF_HEIGHT + 0.05, Architecture.WALL_HEIGHT, &"wall")

	_lock = Node3D.new()
	_lock.name = "Lock"
	add_child(_lock)
	var plate: Rect2 = Rect2(-0.14, -LEAF_THICKNESS * 0.5 - 0.03, 0.28, LEAF_THICKNESS + 0.06)
	_add_box(_lock, "Plate", plate, 1.05, 1.45, &"iron")


## A box over [param area], in metres with the door's own z as its y, from [param bottom]
## to [param top], finished in [param kind], under [param parent].
func _add_box(
	parent: Node3D, part: String, area: Rect2, bottom: float, top: float, kind: StringName
) -> void:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	ViewMeshes.add_box(tool, area, bottom, top)
	tool.generate_tangents()
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = part
	node.mesh = tool.commit()
	node.material_override = WorldMaterials.surface(kind)
	parent.add_child(node)
