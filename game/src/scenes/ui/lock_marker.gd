class_name LockMarker
extends Control
## Brackets round the creature the player is locked on to.
##
## Drawn on the interface layer through whichever camera the floor is drawn with, like the
## health bars, and only while the lock holds. The lock lets go the moment the darkness
## hides its target, so the marker can never say where something unseen is.

## How far the brackets stand off the body, how long each arm of one is, and how thick.
const PAD: float = 4.0
const ARM: float = 7.0
const THICK: float = 2.0

## How tall a creature is drawn when nothing says otherwise, in pixels, and how wide the
## brackets are for how tall.
const ORDINARY_HEIGHT: float = 56.0
const WIDTH_SHARE: float = 0.62

const COLOUR: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.7)

var _lock: LockOn = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Watches [param lock] for its target.
func watch(lock: LockOn) -> void:
	_lock = lock


func _process(_delta: float) -> void:
	queue_redraw()


## Where the brackets go round the target on screen, or nowhere without one.
func marker_rect() -> Rect2:
	var target: Node2D = null if _lock == null else _lock.get_target()
	if target == null:
		return Rect2()
	var height: float = ORDINARY_HEIGHT
	var creature: Enemy = target as Enemy
	if creature != null and creature.definition != null:
		height = WorldView.drawn_height(
			self, creature.definition.id, creature.definition.silhouette_height
		)
	var feet: Vector2 = WorldView.to_screen(self, target.global_position)
	var head: Vector2 = WorldView.to_screen(self, target.global_position, Vector2(0.0, -height))
	var tall: float = maxf(8.0, feet.y - head.y)
	var wide: float = tall * WIDTH_SHARE
	var box: Rect2 = Rect2(Vector2(feet.x - wide * 0.5, head.y), Vector2(wide, tall)).grow(PAD)
	return Rect2(box.position.round(), box.size.round())


func _draw() -> void:
	var box: Rect2 = marker_rect()
	if not box.has_area():
		return
	for shade: Array in [[Vector2.ONE, COLOUR_SHADOW], [Vector2.ZERO, COLOUR]]:
		var shift: Vector2 = shade[0]
		var ink: Color = shade[1]
		for corner: Vector2 in [
			box.position,
			Vector2(box.end.x, box.position.y),
			Vector2(box.position.x, box.end.y),
			box.end,
		]:
			# Two arms from each corner, along the edge and down or up the side, both inside
			# the box so every corner is the same shape.
			var left: bool = corner.x == box.position.x
			var top: bool = corner.y == box.position.y
			var edge_x: float = corner.x if left else corner.x - THICK
			var edge_y: float = corner.y if top else corner.y - THICK
			var arm_x: float = corner.x if left else corner.x - ARM
			var arm_y: float = corner.y if top else corner.y - ARM
			draw_rect(Rect2(Vector2(arm_x, edge_y) + shift, Vector2(ARM, THICK)), ink, true)
			draw_rect(Rect2(Vector2(edge_x, arm_y) + shift, Vector2(THICK, ARM)), ink, true)
