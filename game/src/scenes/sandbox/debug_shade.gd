extends Node2D
## A stand-in creature for the darkness sandbox.
##
## Its only job is to prove that concealment hides entities as nodes. If
## darkness were implemented by tinting the screen, this would still be sitting
## in the scene at a known position with a readable sprite, which is exactly the
## information leak the visibility system exists to prevent.
##
## Real enemies arrive in Phase 4.

const COLOUR_BODY: Color = Color(0.62, 0.28, 0.52)
const COLOUR_EYE: Color = Color(0.98, 0.86, 0.45)
const COLOUR_OUTLINE: Color = Color(0.06, 0.05, 0.07)
const PATROL_HALF_WIDTH: float = 136.0
const PATROL_SPEED: float = 0.55

var _origin: Vector2 = Vector2.ZERO
var _phase: float = 0.0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_origin = position
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func _process(delta: float) -> void:
	# It keeps moving while hidden. The player simply is not told about it.
	_phase += delta * PATROL_SPEED
	position = _origin + Vector2(sin(_phase) * PATROL_HALF_WIDTH, 0.0)


func _on_visual_draw() -> void:
	var body: Rect2 = Rect2(-20.0, -56.0, 40.0, 56.0)
	LitTexture.draw_flat_rect(_visual, body.grow(1.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(_visual, body, COLOUR_BODY)
	LitTexture.draw_flat_rect(_visual, Rect2(-12.0, -44.0, 8.0, 8.0), COLOUR_EYE)
	LitTexture.draw_flat_rect(_visual, Rect2(4.0, -44.0, 8.0, 8.0), COLOUR_EYE)
