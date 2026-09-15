class_name FloorBuilder
extends RefCounted
## Turns a [FloorPlan] into nodes.
##
## Nothing here decides anything. Every choice was made by the generator and
## checked by the validator, so this walks the plan and builds exactly what it
## says. Keeping the decisions out of the builder is what lets a floor be
## generated and proven correct a hundred times over without building it.
##
## Walls go through [WallGeometry], so a generated floor gets collision, light
## occlusion and visibility segments from the same rectangles, and Phase 2
## darkness applies to procedural floors with no extra work.

const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const TRAP_SCENE: String = "res://src/scenes/interactables/trap.tscn"
const KEY_SCENE: String = "res://src/scenes/interactables/dungeon_key.tscn"
const EXTRACTION_SCENE: String = "res://src/scenes/interactables/extraction_point.tscn"
const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"

const FLOOR_COLOUR: Color = Color(0.30, 0.27, 0.31)
const FLOOR_EDGE_COLOUR: Color = Color(0.26, 0.23, 0.27)
const WALL_COLOUR: Color = Color(0.46, 0.43, 0.48)
const WALL_EDGE_COLOUR: Color = Color(0.57, 0.54, 0.60)


## What was built, so the level scene can find the pieces again.
class Built:
	extends RefCounted

	var doors: Array[Door] = []
	var traps: Array[Trap] = []
	var torches: Array[Torch] = []
	var extraction: ExtractionPoint = null
	var key: DungeonKey = null
	var enemy_spawns: PackedVector2Array = PackedVector2Array()


## Builds [param plan] under [param parent], registering geometry with
## [param controller].
static func build(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, controller: VisibilityController
) -> Built:
	var built: Built = Built.new()

	WallGeometry.build(parent, _wall_rects(plan, config), controller)
	_build_floor_visual(plan, config, parent)
	_build_doors(plan, config, parent, built)
	_build_contents(plan, parent, built)
	return built


## Every wall on the floor: generated perimeters plus authored interiors.
static func _wall_rects(plan: FloorPlan, config: FloorConfig) -> Array[Rect2]:
	var rects: Array[Rect2] = []

	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var perimeter: Array[Rect2] = RoomGeometry.perimeter_walls(
			room.door_mask, plan.cell_size, config.wall_thickness, config.door_width
		)
		for wall in perimeter:
			rects.append(Rect2(origin + wall.position, wall.size))
		for wall in room.definition.interior_walls:
			rects.append(Rect2(origin + wall.position, wall.size))

	return rects


static func _build_floor_visual(plan: FloorPlan, config: FloorConfig, parent: Node2D) -> void:
	var floors: Array[Rect2] = []
	for room in plan.rooms:
		var origin: Vector2 = plan.cell_origin(room.cell)
		var interior: Rect2 = RoomGeometry.interior(plan.cell_size, config.wall_thickness)
		floors.append(Rect2(origin + interior.position, interior.size))

		# The passage between two rooms needs floor too, or a doorway reads as a
		# hole in the ground.
		for side in RoomSide.to_array(room.door_mask):
			var centre: Vector2 = origin + RoomGeometry.door_offset(side, plan.cell_size)
			var panel: Rect2 = RoomGeometry.door_panel(
				side, config.wall_thickness, config.door_width
			)
			floors.append(Rect2(centre + panel.position, panel.size))

	var walls: Array[Rect2] = _wall_rects(plan, config)
	var canvas: Node2D = Node2D.new()
	canvas.name = "FloorVisual"
	canvas.z_index = -10
	canvas.draw.connect(_draw_floor.bind(canvas, floors, walls))
	parent.add_child(canvas)
	canvas.queue_redraw()


static func _draw_floor(canvas: Node2D, floors: Array[Rect2], walls: Array[Rect2]) -> void:
	for piece in floors:
		canvas.draw_rect(piece.grow(1.0), FLOOR_EDGE_COLOUR, true)
		canvas.draw_rect(piece, FLOOR_COLOUR, true)
	for wall in walls:
		canvas.draw_rect(wall.grow(1.0), WALL_EDGE_COLOUR, true)
		canvas.draw_rect(wall, WALL_COLOUR, true)


static func _build_doors(
	plan: FloorPlan, config: FloorConfig, parent: Node2D, built: Built
) -> void:
	var scene: PackedScene = load(DOOR_SCENE)

	for index in plan.doors.size():
		var opening: FloorPlan.Doorway = plan.doors[index]
		var room: FloorPlan.PlacedRoom = plan.rooms[opening.room_a]

		var door: Door = scene.instantiate()
		door.name = "Door%d" % index
		door.panel = RoomGeometry.door_panel(
			opening.side_from_a, config.wall_thickness, config.door_width
		)
		door.locked = opening.locked
		door.key_id = opening.key_id
		door.prompt = "Unlock" if opening.locked else "Open"
		# Doors start shut. A floor of open doorways would give away its shape
		# the moment a torch reached any of them.
		door.closed = true
		parent.add_child(door)
		door.position = (
			plan.cell_origin(room.cell)
			+ RoomGeometry.door_offset(opening.side_from_a, plan.cell_size)
		)
		built.doors.append(door)


static func _build_contents(plan: FloorPlan, parent: Node2D, built: Built) -> void:
	var trap_scene: PackedScene = load(TRAP_SCENE)
	var torch_scene: PackedScene = load(TORCH_SCENE)

	for room in plan.rooms:
		for position in room.traps:
			var trap: Trap = trap_scene.instantiate()
			parent.add_child(trap)
			trap.global_position = position
			built.traps.append(trap)

		for position in room.lights:
			var torch: Torch = torch_scene.instantiate()
			torch.radius = 82.0
			torch.add_to_group("torch")
			parent.add_child(torch)
			torch.global_position = position
			built.torches.append(torch)

		built.enemy_spawns.append_array(room.enemy_spawns)

	var extraction: ExtractionPoint = load(EXTRACTION_SCENE).instantiate()
	extraction.name = "ExtractionPoint"
	parent.add_child(extraction)
	extraction.global_position = plan.extraction_position
	built.extraction = extraction

	if plan.key_room_index != -1:
		var key: DungeonKey = load(KEY_SCENE).instantiate()
		key.name = "DungeonKey"
		key.key_id = plan.key_id
		parent.add_child(key)
		key.global_position = plan.key_position
		built.key = key
