extends Interactable
## A dev-only interactable used to exercise interaction targeting in the
## sandbox. It has no place in a real dungeon; doors, containers and extraction
## points arrive with Phase 3.

const COLOUR_IDLE: Color = Color(0.42, 0.40, 0.46)
const COLOUR_USED: Color = Color(0.52, 0.76, 0.56)
const COLOUR_LOCKED: Color = Color(0.36, 0.24, 0.26)
const COLOUR_OUTLINE: Color = Color(0.07, 0.07, 0.09)
const SIZE: Vector2 = Vector2(48.0, 48.0)

## Number of times this plinth has been used, shown in the sandbox readout.
var use_count: int = 0

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func _on_interact(_actor: Node) -> void:
	use_count += 1
	_visual.queue_redraw()


func _on_visual_draw() -> void:
	var body: Rect2 = Rect2(-SIZE * 0.5, SIZE)
	LitTexture.draw_flat_rect(_visual, body.grow(1.0), COLOUR_OUTLINE)
	LitTexture.draw_flat_rect(_visual, body, _colour())


func _colour() -> Color:
	if not enabled:
		return COLOUR_LOCKED
	return COLOUR_USED if use_count > 0 else COLOUR_IDLE
