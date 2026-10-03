class_name TrailerOverlay
extends Control
## What the trailer lays over the game: cinema bars, a fade to and from black, captions, and
## the title, all in the game's own painted font.

const BAR: float = 52.0
const CAPTION_SCALE: float = 3.0
const TITLE_SCALE: float = 6.0
const INK: Color = Color(0.93, 0.86, 0.72)
const FAINT: Color = Color(0.66, 0.6, 0.52)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.85)

## How black the screen is, from nought to one.
var fade: float = 1.0:
	set(value):
		fade = clampf(value, 0.0, 1.0)
		queue_redraw()

## The caption, how visible it is, and where: across the middle or low on the left.
var caption: String = "":
	set(value):
		caption = value
		queue_redraw()
var caption_alpha: float = 0.0:
	set(value):
		caption_alpha = clampf(value, 0.0, 1.0)
		queue_redraw()
var caption_low: bool = false

## The smaller line under the caption.
var subcaption: String = "":
	set(value):
		subcaption = value
		queue_redraw()

## Whether the title is up, and how visible.
var title_alpha: float = 0.0:
	set(value):
		title_alpha = clampf(value, 0.0, 1.0)
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)


func _draw() -> void:
	var view: Vector2 = size
	if fade > 0.0:
		draw_rect(Rect2(Vector2.ZERO, view), Color(0, 0, 0, fade))
	draw_rect(Rect2(0.0, 0.0, view.x, BAR), Color.BLACK)
	draw_rect(Rect2(0.0, view.y - BAR, view.x, BAR), Color.BLACK)
	if caption_alpha > 0.0 and caption != "":
		if caption_low:
			_write(caption, Vector2(40.0, view.y - BAR - 70.0), CAPTION_SCALE, INK, caption_alpha)
			if subcaption != "":
				_write(subcaption, Vector2(42.0, view.y - BAR - 30.0), 2.0, FAINT, caption_alpha)
		else:
			_write_centred(caption, view.y * 0.5 - 20.0, CAPTION_SCALE, INK, caption_alpha)
			if subcaption != "":
				_write_centred(subcaption, view.y * 0.5 + 24.0, 2.0, FAINT, caption_alpha)
	if title_alpha > 0.0:
		_write_centred("THE DESCENT", view.y * 0.5 - 60.0, TITLE_SCALE, INK, title_alpha)
		var rule: float = float(PixelText.width_of("THE DESCENT")) * TITLE_SCALE
		draw_rect(
			Rect2((view.x - rule) * 0.5, view.y * 0.5 + 22.0, rule, 3.0),
			Color(0.75, 0.45, 0.2, title_alpha * 0.8)
		)
		_write_centred(
			"take what you can. get out alive.", view.y * 0.5 + 40.0, 2.0, FAINT, title_alpha
		)


func _write_centred(line: String, top: float, scale: float, ink: Color, alpha: float) -> void:
	var width: float = float(PixelText.width_of(line)) * scale
	_write(line, Vector2((size.x - width) * 0.5, top), scale, ink, alpha)


func _write(line: String, at: Vector2, scale: float, ink: Color, alpha: float) -> void:
	for offset: Vector2 in [Vector2(scale, scale), Vector2.ZERO]:
		draw_set_transform((at + offset).round(), 0.0, Vector2(scale, scale))
		var tint: Color = SHADOW if offset != Vector2.ZERO else ink
		PixelText.draw(self, line, Vector2.ZERO, Color(tint, tint.a * alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
