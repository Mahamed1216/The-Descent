class_name ContactShadow
extends Node2D
## The patch of floor a body keeps the light off, drawn under its feet.
##
## Without one a character is painted onto the floor rather than standing on it: the
## sprite is lit, the stone around it is lit, and nothing says where one meets the
## other. A dark oval where the feet are is the oldest way of saying it, and it is
## most of what makes a figure in a torch's circle read as a solid thing in a room.
##
## Black at part strength, drawn on the world canvas like everything else, so it only
## darkens floor that some light is already reaching: in the dark it is black on black.
## It belongs to the character it is under, so a creature hidden by the darkness takes
## its shadow with it and a shadow can never show where something is that the player
## cannot see.
##
## Stepped rather than smooth: a solid core and a fainter rim, each with hard pixel
## edges, which is how a pixel artist draws something soft.

## How much deeper than it is wide the oval is. The floor is seen from above and in
## front, so a round patch under a body is drawn squashed.
const DEPTH_RATIO: float = 0.34

## How much of the light the core and the rim take away.
const CORE_STRENGTH: float = 0.5
const RIM_STRENGTH: float = 0.26

## How much of the oval's width the core takes up.
const CORE_SHARE: float = 0.7

## How much wider than the body that casts it the shadow is: a stance is wider than a
## silhouette's middle, and the shadow has to show round the feet to be seen at all.
const SPREAD: float = 1.25

## How wide the shadow is, in pixels.
@export_range(4.0, 256.0, 1.0) var width: float = 40.0:
	set(value):
		width = value
		queue_redraw()


## A shadow [param across] pixels wide under [param parent]'s feet, drawn before
## anything else [param parent] holds so the body stands on it.
static func attach(parent: Node2D, across: float) -> ContactShadow:
	var shadow: ContactShadow = ContactShadow.new()
	shadow.name = "Shadow"
	shadow.width = across
	parent.add_child(shadow)
	parent.move_child(shadow, 0)
	return shadow


func _draw() -> void:
	var half: Vector2 = Vector2(width * 0.5, width * 0.5 * DEPTH_RATIO)
	var core: Vector2 = half * CORE_SHARE
	for row in range(-ceili(half.y), ceili(half.y) + 1):
		var outer: int = _half_width_at(float(row), half)
		if outer <= 0:
			continue
		var inner: int = _half_width_at(float(row), core)
		var y: float = float(row)
		if inner > 0:
			draw_rect(Rect2(-inner, y, inner * 2, 1.0), Color(0, 0, 0, CORE_STRENGTH))
			draw_rect(Rect2(-outer, y, outer - inner, 1.0), Color(0, 0, 0, RIM_STRENGTH))
			draw_rect(Rect2(inner, y, outer - inner, 1.0), Color(0, 0, 0, RIM_STRENGTH))
		else:
			draw_rect(Rect2(-outer, y, outer * 2, 1.0), Color(0, 0, 0, RIM_STRENGTH))


## Half the width of an oval of [param radii] on the row [param row] pixels from its
## middle, in whole pixels.
func _half_width_at(row: float, radii: Vector2) -> int:
	if radii.y <= 0.0 or absf(row) > radii.y:
		return 0
	var across: float = radii.x * sqrt(maxf(0.0, 1.0 - (row * row) / (radii.y * radii.y)))
	return roundi(across)
