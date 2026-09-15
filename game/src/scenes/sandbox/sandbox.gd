extends Node2D
## Phase 2 darkness sandbox.
##
## Laid out so each of the four Phase 2 acceptance criteria can be walked into
## and checked by hand, not only asserted in a test:
##
## 1. **An unlit adjacent room is black.** The east room has no light of its own
##    until its brazier is touched. Standing in the open doorway shows nothing
##    but the doorway.
## 2. **Closed doors block vision.** The north room's brazier is already lit, and
##    the room stays completely black until its door is opened.
## 3. **A long corridor disappears.** The west corridor runs past the torch
##    radius and past the view distance, and ends in black either way.
## 4. **Removing a torch immediately hides live information.** Press F to put the
##    carried torch out. The wandering shade in the east room vanishes the
##    instant the light dies, because it is hidden as a node rather than dimmed.
##
## Wall geometry is declared once and used to build collision, light occluders
## and occlusion segments together, through [WallGeometry].

const WALLS: Array[Rect2] = [
	# Starting chamber, west side, split to leave the corridor mouth open
	# between y = -20 and y = 28.
	Rect2(-120.0, -80.0, 8.0, 60.0),
	Rect2(-120.0, 28.0, 8.0, 60.0),
	# Starting chamber, north side, split to leave the doorway the north door
	# fills, between x = -18 and x = 18.
	Rect2(-120.0, -80.0, 102.0, 8.0),
	Rect2(18.0, -80.0, 50.0, 8.0),
	Rect2(-120.0, 80.0, 176.0, 8.0),
	# East dividing wall, with a doorway gap between y = -14 and y = 14.
	Rect2(48.0, -80.0, 8.0, 66.0),
	Rect2(48.0, 14.0, 8.0, 74.0),
	# East room.
	Rect2(48.0, -80.0, 180.0, 8.0),
	Rect2(48.0, 80.0, 180.0, 8.0),
	Rect2(220.0, -80.0, 8.0, 168.0),
	# North room, reached through the door in the wall above.
	Rect2(-60.0, -220.0, 8.0, 148.0),
	Rect2(60.0, -220.0, 8.0, 148.0),
	Rect2(-60.0, -220.0, 128.0, 8.0),
	# West corridor, long enough to run out of both light and view distance.
	Rect2(-460.0, -28.0, 340.0, 8.0),
	Rect2(-460.0, 28.0, 340.0, 8.0),
	Rect2(-468.0, -28.0, 8.0, 64.0),
]

const FLOORS: Array[Rect2] = [
	Rect2(-112.0, -72.0, 160.0, 152.0),
	Rect2(56.0, -72.0, 164.0, 152.0),
	Rect2(-52.0, -212.0, 112.0, 140.0),
	Rect2(-460.0, -20.0, 348.0, 48.0),
]

const FLOOR_COLOUR: Color = Color(0.30, 0.27, 0.31)
const WALL_COLOUR: Color = Color(0.46, 0.43, 0.48)
const WALL_EDGE_COLOUR: Color = Color(0.57, 0.54, 0.60)

const TORCH_SCENE: String = "res://src/scenes/vision/torch.tscn"
const DOOR_SCENE: String = "res://src/scenes/interactables/door.tscn"
const SHADE_SCENE: String = "res://src/scenes/sandbox/debug_shade.tscn"

var _carried_torch: Torch = null
var _east_brazier: Torch = null
var _north_door: Door = null

@onready var _player: Player = %Player
@onready var _camera: Camera2D = %Camera
@onready var _visibility: VisibilityController = %Visibility
@onready var _readout: Label = %Readout
@onready var _geometry: Node2D = %Geometry


func _ready() -> void:
	WallGeometry.build(_geometry, WALLS, _visibility)
	_geometry.draw.connect(_on_geometry_draw)
	_geometry.queue_redraw()

	_visibility.set_viewer(_player)
	_build_lights()
	_build_doors()
	_build_shade()

	Log.info("Sandbox", "phase 2 darkness sandbox ready")


func _process(_delta: float) -> void:
	_camera.global_position = _player.global_position.round()
	_readout.text = _describe_state()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("torch_toggle"):
		_carried_torch.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("torch_drop"):
		_drop_or_take_torch()
		get_viewport().set_input_as_handled()


func _build_lights() -> void:
	var scene: PackedScene = load(TORCH_SCENE)

	# Carried torch. Parented to the player so it moves with them, which is what
	# makes the light both an advantage and a give-away.
	_carried_torch = scene.instantiate()
	_carried_torch.name = "CarriedTorch"
	_carried_torch.radius = 74.0
	_carried_torch.add_to_group("torch")
	_player.add_child(_carried_torch)
	_carried_torch.position = Vector2(0.0, -6.0)

	# East room brazier, unlit. Touch it to light the adjacent room.
	_east_brazier = scene.instantiate()
	_east_brazier.name = "EastBrazier"
	_east_brazier.radius = 96.0
	_east_brazier.lit = false
	_east_brazier.add_to_group("torch")
	_east_brazier.position = Vector2(150.0, 0.0)
	add_child(_east_brazier)

	# North room brazier, already burning behind a closed door. The room must
	# stay black until the door opens.
	var north_brazier: Torch = scene.instantiate()
	north_brazier.name = "NorthBrazier"
	north_brazier.radius = 110.0
	north_brazier.add_to_group("torch")
	north_brazier.position = Vector2(0.0, -150.0)
	add_child(north_brazier)


func _build_doors() -> void:
	var scene: PackedScene = load(DOOR_SCENE)

	_north_door = scene.instantiate()
	_north_door.name = "NorthDoor"
	_north_door.panel = Rect2(-18.0, -4.0, 36.0, 8.0)
	_north_door.position = Vector2(0.0, -76.0)
	_north_door.prompt = "Open door"
	add_child(_north_door)


func _build_shade() -> void:
	# A stand-in for a creature. It exists to prove that darkness hides entities
	# as nodes rather than merely drawing them dark.
	var shade: Node2D = load(SHADE_SCENE).instantiate()
	shade.position = Vector2(140.0, 30.0)
	add_child(shade)


func _drop_or_take_torch() -> void:
	if _carried_torch.get_parent() == _player:
		# Placed torches stay where they were left, lighting a room the player
		# has walked away from.
		var world_position: Vector2 = _carried_torch.global_position
		_carried_torch.reparent(self)
		_carried_torch.global_position = world_position
	else:
		_carried_torch.reparent(_player)
		_carried_torch.position = Vector2(0.0, -6.0)


func _on_geometry_draw() -> void:
	for floor_rect in FLOORS:
		_geometry.draw_rect(floor_rect, FLOOR_COLOUR, true)
	for wall in WALLS:
		_geometry.draw_rect(wall.grow(1.0), WALL_EDGE_COLOUR, true)
		_geometry.draw_rect(wall, WALL_COLOUR, true)


func _describe_state() -> String:
	var field: VisionField = _visibility.get_field()
	var carried: bool = _carried_torch.get_parent() == _player
	var target: Node = _player.get_interaction_target()

	return (
		"\n"
		. join(
			PackedStringArray(
				[
					(
						"torch     %s, %s"
						% [
							"lit" if _carried_torch.lit else "OUT",
							"carried" if carried else "placed",
						]
					),
					"light     %.2f at feet" % field.light_level_at(_player.global_position),
					"explored  %d cells" % _visibility.get_explored_map().get_explored_count(),
					"target    %s" % ("-" if target == null else str(target.get("prompt"))),
					"fps       %d" % Engine.get_frames_per_second(),
				]
			)
		)
	)
