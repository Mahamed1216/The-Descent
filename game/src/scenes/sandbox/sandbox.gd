extends Node2D
## Phase 1 development sandbox.
##
## A lit room used to exercise movement, collision, stamina, dodging, facing and
## interaction targeting before the dungeon exists.
##
## This scene is deliberately fully lit and is NOT how the game looks. Darkness
## is a gameplay system and arrives in Phase 2, at which point this scene keeps
## its geometry but loses its free visibility. Nothing here should be taken as
## art direction.
##
## Wall geometry is declared once in [constant WALLS] and used to build both the
## collision bodies and the drawn rectangles, so the two cannot drift apart.

## Wall rectangles in world pixels: an outer room plus interior cover.
const WALLS: Array[Rect2] = [
	# Outer boundary.
	Rect2(-160.0, -120.0, 320.0, 8.0),
	Rect2(-160.0, 112.0, 320.0, 8.0),
	Rect2(-160.0, -120.0, 8.0, 240.0),
	Rect2(152.0, -120.0, 8.0, 240.0),
	# Interior cover, to make collision and corners obvious.
	Rect2(-60.0, -40.0, 8.0, 64.0),
	Rect2(-60.0, -40.0, 56.0, 8.0),
	Rect2(40.0, 16.0, 64.0, 8.0),
	Rect2(40.0, -56.0, 8.0, 48.0),
]

const WALL_COLOUR: Color = Color(0.20, 0.19, 0.23)
const WALL_EDGE_COLOUR: Color = Color(0.29, 0.28, 0.33)
const FLOOR_COLOUR: Color = Color(0.11, 0.10, 0.13)

const PLINTH_SCENE: String = "res://src/scenes/interactables/debug_plinth.tscn"
const PLINTH_POSITIONS: Array[Vector2] = [
	Vector2(-90.0, 60.0),
	Vector2(90.0, -70.0),
	# A close pair, to show that facing decides which one is selected.
	Vector2(0.0, 70.0),
	Vector2(26.0, 70.0),
]

@onready var _player: Player = %Player
@onready var _camera: Camera2D = %Camera
@onready var _readout: Label = %Readout
@onready var _geometry: Node2D = %Geometry


func _ready() -> void:
	_build_walls()
	_build_plinths()
	_geometry.draw.connect(_on_geometry_draw)
	_geometry.queue_redraw()
	Log.info("Sandbox", "phase 1 sandbox ready, lighting arrives in phase 2")


func _process(_delta: float) -> void:
	# The camera is snapped to whole pixels. A camera on a fractional position
	# makes every sprite in the scene shimmer against the pixel grid.
	_camera.global_position = _player.global_position.round()
	_readout.text = _describe_state()


func _build_walls() -> void:
	var body: StaticBody2D = StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = 1
	body.collision_mask = 0
	for wall in WALLS:
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = wall.size
		var collider: CollisionShape2D = CollisionShape2D.new()
		collider.shape = shape
		collider.position = wall.get_center()
		body.add_child(collider)
	add_child(body)


func _build_plinths() -> void:
	var scene: PackedScene = load(PLINTH_SCENE)
	for position in PLINTH_POSITIONS:
		var plinth: Node2D = scene.instantiate()
		plinth.position = position
		add_child(plinth)


func _on_geometry_draw() -> void:
	_geometry.draw_rect(Rect2(-160.0, -120.0, 320.0, 240.0), FLOOR_COLOUR, true)
	for wall in WALLS:
		_geometry.draw_rect(wall.grow(1.0), WALL_EDGE_COLOUR, true)
		_geometry.draw_rect(wall, WALL_COLOUR, true)


func _describe_state() -> String:
	var stamina: StaminaPool = _player.get_stamina()
	var target: Node = _player.get_interaction_target()
	var target_text: String = "-"
	if target != null:
		target_text = "%s (%s)" % [str(target.get("prompt")), target.name]

	return (
		"\n"
		. join(
			PackedStringArray(
				[
					"state    %s" % Player.State.keys()[_player.state],
					"facing   %s" % Facing.Direction.keys()[_player.facing],
					(
						"stamina  %d / %d%s"
						% [
							roundi(stamina.get_current()),
							roundi(stamina.get_capacity()),
							"  EXHAUSTED" if stamina.is_exhausted() else "",
						]
					),
					"speed    %d px/s" % roundi(_player.velocity.length()),
					"target   %s" % target_text,
					"fps      %d" % Engine.get_frames_per_second(),
				]
			)
		)
	)
