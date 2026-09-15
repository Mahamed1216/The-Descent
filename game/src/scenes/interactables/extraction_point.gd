class_name ExtractionPoint
extends Interactable
## The way out of a floor.
##
## The design bible makes extraction the moment a run's value becomes real: loot
## is only yours once you are through the gate. Phase 6 adds the rules that make
## that tense, such as gates that open periodically, need an item, or take only
## one player. Phase 3 delivers the reachable gate itself.
##
## Deliberately NOT concealed. An extraction point is architecture, not
## information: the design bible says players do not automatically know where
## extraction is, and they do not, because it is only visible once they have
## light and line of sight to it like any other wall.

## Emitted when a run is extracted through this gate.
signal extracted(actor: Node)

const COLOUR_FRAME: Color = Color(0.36, 0.52, 0.44)
const COLOUR_GLOW: Color = Color(0.52, 0.84, 0.70)
const COLOUR_OUTLINE: Color = Color(0.05, 0.07, 0.06)
const SIZE: Vector2 = Vector2(28.0, 36.0)

## Whether the gate is usable. Phase 6 drives this from an extraction rule.
@export var open: bool = true

@onready var _visual: Node2D = $Visual


func _ready() -> void:
	_visual.draw.connect(_on_visual_draw)
	_visual.queue_redraw()


func can_interact(actor: Node) -> bool:
	return open and super.can_interact(actor)


func _on_interact(actor: Node) -> void:
	Log.info("Extraction", "run extracted on floor %d" % RunState.floor_number)
	RunState.end_run(true)
	extracted.emit(actor)


func _on_visual_draw() -> void:
	var frame: Rect2 = Rect2(-SIZE.x * 0.5, -SIZE.y, SIZE.x, SIZE.y)
	_visual.draw_rect(frame.grow(1.0), COLOUR_OUTLINE, true)
	_visual.draw_rect(frame, COLOUR_FRAME, true)
	if open:
		_visual.draw_rect(frame.grow(-5.0), COLOUR_GLOW, true)
