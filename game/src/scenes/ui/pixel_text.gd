class_name PixelText
extends RefCounted
## Writes a string in the painted font, one glyph at a time.
##
## Everything the interface says goes through here rather than through a [Label],
## so there is one answer to what text looks like and it is the same answer as the
## floor, the props and the items: pixels on the locked palette at the game's own
## resolution.
##
## The atlas is painted in white and tinted as it is drawn, so a line of text can be
## any colour the interface needs without a second copy of the letters.

const ATLAS: String = "res://assets/ui/glyphs.png"

static var _atlas: Texture2D = null


## Writes [param line] with its top left corner at [param at].
##
## Returns where the line ended, so a caller can write a second colour straight
## after the first without measuring anything.
static func draw(
	canvas: CanvasItem, line: String, at: Vector2, tint: Color = Color.WHITE
) -> Vector2:
	var pen: Vector2 = at
	for index in line.length():
		var letter: String = line[index]
		if letter != " ":
			var region: Rect2i = GlyphPainter.region_of(letter)
			canvas.draw_texture_rect_region(
				texture(), Rect2(pen, Vector2(GlyphPainter.CELL)), Rect2(region), tint
			)
		pen.x += GlyphPainter.ADVANCE
	return Vector2(pen.x - (GlyphPainter.ADVANCE - GlyphPainter.CELL.x), at.y)


## Writes [param line] so that it ends at [param right], for numbers that should
## line up down a column.
static func draw_right(
	canvas: CanvasItem, line: String, right: Vector2, tint: Color = Color.WHITE
) -> void:
	draw(canvas, line, Vector2(right.x - float(GlyphPainter.width_of(line)), right.y), tint)


## Writes several lines, each under the last.
static func draw_lines(
	canvas: CanvasItem, lines: PackedStringArray, at: Vector2, tint: Color = Color.WHITE
) -> void:
	for index in lines.size():
		draw(canvas, lines[index], at + Vector2(0.0, float(index * GlyphPainter.LINE_HEIGHT)), tint)


## How wide [param line] is once written, in pixels.
static func width_of(line: String) -> int:
	return GlyphPainter.width_of(line)


## [param text] broken into lines no wider than [param width] pixels, at spaces.
##
## A single word too long for the width is left whole on a line of its own rather
## than cut, since a word broken in half reads worse than one that overhangs.
static func wrap(text: String, width: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var current: String = ""
	for word in text.split(" ", false):
		var tried: String = word if current == "" else "%s %s" % [current, word]
		if current != "" and width_of(tried) > width:
			lines.append(current)
			current = word
		else:
			current = tried
	if current != "":
		lines.append(current)
	return lines


## The font, loaded once for the whole interface.
static func texture() -> Texture2D:
	if _atlas == null:
		_atlas = load(ATLAS) as Texture2D
	return _atlas
