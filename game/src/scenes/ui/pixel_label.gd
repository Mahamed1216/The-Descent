class_name PixelLabel
extends Control
## A line or two of text in the painted font, where a [Label] used to be.
##
## Exists so the screens can keep their shape while the letters change material.
## Everything that set `.text` on a label still sets `.text` on this, and what
## comes out is pixels on the locked palette at the game's own resolution instead
## of a vector face hinted at eight points and scaled by three.
##
## Wraps nothing and measures nothing. At this size a line that does not fit is a
## line that was written too long, and the screens are laid out to the pixel.

## What to write. Newlines start a new line.
@export_multiline var text: String = "":
	set(value):
		text = value
		queue_redraw()

## What colour to write it in.
@export var ink: Color = Color(0.82, 0.80, 0.76):
	set(value):
		ink = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if text.is_empty():
		return
	PixelText.draw_lines(self, text.split("\n"), Vector2.ZERO, ink)


## How wide the longest line is, in pixels.
func width() -> int:
	var widest: int = 0
	for line in text.split("\n"):
		widest = maxi(widest, PixelText.width_of(line))
	return widest
