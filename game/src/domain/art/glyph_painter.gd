class_name GlyphPainter
extends RefCounted
## Paints the letters the interface is written in.
##
## `ART_DIRECTION.md` asks for one pixel resolution across sprites, tiles, effects
## and interface, and names the failure to avoid: smooth vector UI beside coarse
## sprites. Godot's default font is a vector face, so every label in the game was
## hinted and anti-aliased at eight pixels and then scaled by three, which is the
## one thing the art direction rules out. A painted font cannot do that: it is
## pixels, at the same scale as the floor behind it.
##
## Ten wide and sixteen tall, re-authored at the world scale of decision 0011.
## The font was five by eight when the viewport was 480x270; doubling the viewport
## without redrawing the letters would have halved the size they read at. Scaling
## the old face by two would have kept the size and made every stroke a 2x2 block,
## which is the mixed-density failure the art direction rules out, so the letters
## are drawn again with the pixels they now have: two pixel stems, real shoulders
## on the round letters, and a descender that is three rows rather than one.
##
## Capitals stand on rows zero to eleven, lowercase x-heights on rows four to
## eleven, ascenders reach row zero and descenders fall to row fourteen. A glyph is
## followed by two clear columns, so the step from one letter to the next is twelve.
##
## Authored as rows of dots and hashes rather than as draw calls, because a letter
## is a picture of itself: a change to how the letter 'g' looks is a change anyone
## can read in the diff. The pictures live in [GlyphMarks], [GlyphCapitals] and
## [GlyphLowercase] rather than here, because eighty eight of them drawn that way
## is longer than this project lets one file be; the split follows the three runs
## [constant ORDER] is already written in. This file keeps the metrics and the
## painting, which is the part worth reading as code.

## The cell a glyph is painted in.
const CELL: Vector2i = Vector2i(10, 16)

## How far along the next glyph starts: the cell, and two clear columns after it.
const ADVANCE: int = 12

## How far down the next line starts.
const LINE_HEIGHT: int = 18

## Glyphs per row of the atlas.
const COLUMNS: int = 16

## A clear pixel between glyphs in the atlas, so nothing of one letter can be
## sampled while another is drawn, and so the atlas can be read by eye.
const PAD: int = 1

## Painted in place of a character nobody has drawn, so a gap in the font shows
## rather than hides.
const MISSING: String = "¿"

## The order the glyphs are laid out in, which is how a region is found without
## depending on a dictionary's own ordering. `glyph_painter_test` holds it against
## the blocks, so the two cannot come apart.
const ORDER: String = (
	" !\"#%&'()*+,-./0123456789:;<=>?@"
	+ "ABCDEFGHIJKLMNOPQRSTUVWXYZ[]_"
	+ "abcdefghijklmnopqrstuvwxyz¿"
)

## The three blocks the letters are drawn in, in the order they are laid out.
const BLOCKS: Array = [GlyphMarks.ROWS, GlyphCapitals.ROWS, GlyphLowercase.ROWS]


## Paints the whole atlas: every glyph in [constant ORDER], in white.
##
## White, and tinted where it is drawn, because a letter is the same shape in every
## colour the interface writes in and an atlas per colour is an atlas that can fall
## out of step with the others.
static func paint() -> Image:
	var size: Vector2i = atlas_size()
	var atlas: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for index in ORDER.length():
		var at: Vector2i = region_of(ORDER[index]).position
		var rows: Array = rows_of(ORDER[index])
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				if row[x] == "#":
					atlas.set_pixel(at.x + x, at.y + y, Color.WHITE)
	return atlas


## The size the atlas needs for every glyph there is.
static func atlas_size() -> Vector2i:
	var rows: int = int(ceil(float(ORDER.length()) / float(COLUMNS)))
	return Vector2i(COLUMNS, rows) * (CELL + Vector2i(PAD, PAD))


## Where [param letter] sits in the atlas, or the missing glyph's place if nobody
## has painted it.
static func region_of(letter: String) -> Rect2i:
	var index: int = ORDER.find(letter)
	if index < 0:
		index = ORDER.find(MISSING)
	var cell: Vector2i = Vector2i(index % COLUMNS, index / COLUMNS)
	return Rect2i(cell * (CELL + Vector2i(PAD, PAD)), CELL)


## The sixteen rows [param letter] is drawn as, or nothing if nobody drew it.
static func rows_of(letter: String) -> Array:
	for block: Dictionary in BLOCKS:
		if block.has(letter):
			return block[letter]
	return []


## Every letter anybody has drawn, in the order the blocks hold them.
static func drawn() -> PackedStringArray:
	var letters: PackedStringArray = PackedStringArray()
	for block: Dictionary in BLOCKS:
		for letter: String in block.keys():
			letters.append(letter)
	return letters


## Whether [param letter] has been painted.
static func has_glyph(letter: String) -> bool:
	return not rows_of(letter).is_empty()


## How wide [param line] is once written, in pixels.
##
## The last glyph's trailing column is not counted, so a string measured this way
## is the ink rather than the ink plus a space.
static func width_of(line: String) -> int:
	if line.is_empty():
		return 0
	return line.length() * ADVANCE - (ADVANCE - CELL.x)
