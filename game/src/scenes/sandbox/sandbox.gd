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
	# between y = -40 and y = 56.
	Rect2(-480.0, -320.0, 32.0, 240.0),
	Rect2(-480.0, 112.0, 32.0, 240.0),
	# Starting chamber, north side, split to leave the doorway the north door
	# fills, between x = -36 and x = 36.
	Rect2(-480.0, -320.0, 408.0, 32.0),
	Rect2(72.0, -320.0, 200.0, 32.0),
	Rect2(-480.0, 320.0, 704.0, 32.0),
	# East dividing wall, with a doorway gap between y = -28 and y = 28.
	Rect2(192.0, -320.0, 32.0, 264.0),
	Rect2(192.0, 56.0, 32.0, 296.0),
	# East room.
	Rect2(192.0, -320.0, 720.0, 32.0),
	Rect2(192.0, 320.0, 720.0, 32.0),
	Rect2(880.0, -320.0, 32.0, 672.0),
	# North room, reached through the door in the wall above.
	Rect2(-240.0, -880.0, 32.0, 592.0),
	Rect2(240.0, -880.0, 32.0, 592.0),
	Rect2(-240.0, -880.0, 512.0, 32.0),
	# West corridor, long enough to run out of both light and view distance.
	Rect2(-1840.0, -112.0, 1360.0, 32.0),
	Rect2(-1840.0, 112.0, 1360.0, 32.0),
	Rect2(-1872.0, -112.0, 32.0, 256.0),
]

const FLOORS: Array[Rect2] = [
	Rect2(-448.0, -288.0, 640.0, 608.0),
	Rect2(224.0, -288.0, 656.0, 608.0),
	Rect2(-208.0, -848.0, 448.0, 560.0),
	Rect2(-1840.0, -80.0, 1392.0, 192.0),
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
@onready var _readout: PixelLabel = %Readout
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


func _build_lights() -> void:
	var scene: PackedScene = load(TORCH_SCENE)

	# Carried torch. Parented to the player so it moves with them, which is what
	# makes the light both an advantage and a give-away.
	_carried_torch = scene.instantiate()
	_carried_torch.name = "CarriedTorch"
	_carried_torch.radius = 296.0
	_carried_torch.add_to_group("torch")
	add_child(_carried_torch)
	# Carrying, lighting and putting down a torch are the player's behaviour, so
	# the sandbox only supplies the light. It used to own all three, which is why
	# F and G did nothing at all on a real dungeon floor.
	_player.attach_torch(_carried_torch, self)

	# East room brazier, unlit. Touch it to light the adjacent room.
	_east_brazier = scene.instantiate()
	_east_brazier.name = "EastBrazier"
	_east_brazier.radius = 384.0
	_east_brazier.lit = false
	_east_brazier.add_to_group("torch")
	_east_brazier.position = Vector2(600.0, 0.0)
	add_child(_east_brazier)

	# North room brazier, already burning behind a closed door. The room must
	# stay black until the door opens.
	var north_brazier: Torch = scene.instantiate()
	north_brazier.name = "NorthBrazier"
	north_brazier.radius = 440.0
	north_brazier.add_to_group("torch")
	north_brazier.position = Vector2(0.0, -600.0)
	add_child(north_brazier)


func _build_doors() -> void:
	var scene: PackedScene = load(DOOR_SCENE)

	_north_door = scene.instantiate()
	_north_door.name = "NorthDoor"
	_north_door.panel = Rect2(-72.0, -16.0, 144.0, 32.0)
	# A north door, so its two halves split across the passage rather than along it.
	_north_door.side = RoomSide.Side.NORTH
	_north_door.position = Vector2(0.0, -304.0)
	_north_door.prompt = "Open door"
	add_child(_north_door)


func _build_shade() -> void:
	# A stand-in for a creature. It exists to prove that darkness hides entities
	# as nodes rather than merely drawing them dark.
	var shade: Node2D = load(SHADE_SCENE).instantiate()
	shade.position = Vector2(560.0, 120.0)
	add_child(shade)


## Drawn at the depth of a real floor's tiles, which is where the scene puts the
## geometry node, so a dropped item or a trap plate lies on top of it.
func _on_geometry_draw() -> void:
	for floor_rect in FLOORS:
		LitTexture.draw_flat_rect(_geometry, floor_rect, FLOOR_COLOUR)
	for wall in WALLS:
		LitTexture.draw_flat_rect(_geometry, wall.grow(1.0), WALL_EDGE_COLOUR)
		LitTexture.draw_flat_rect(_geometry, wall, WALL_COLOUR)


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
