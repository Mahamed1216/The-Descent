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
## Five wide and eight tall, on the shape of the classic dot matrix character set,
## which is a proven set of letters at this size rather than an invented one.
## Capitals stand on rows zero to six, lowercase x-heights on rows two to six, and
## row seven is where a descender goes. A glyph is followed by one clear column, so
## the step from one letter to the next is six.
##
## Authored as rows of dots and hashes rather than as draw calls, because a letter
## is a picture of itself: a change to how the letter 'g' looks is a change anyone
## can read in the diff.

## The cell a glyph is painted in.
const CELL: Vector2i = Vector2i(5, 8)

## How far along the next glyph starts: the cell, and one clear column after it.
const ADVANCE: int = 6

## How far down the next line starts.
const LINE_HEIGHT: int = 9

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
## [constant GLYPHS], so the two cannot come apart.
const ORDER: String = (
	" !\"#%&'()*+,-./0123456789:;<=>?@"
	+ "ABCDEFGHIJKLMNOPQRSTUVWXYZ[]_"
	+ "abcdefghijklmnopqrstuvwxyz¿"
)

## Every letter, as eight rows of five. A hash is painted and a dot is not.
const GLYPHS: Dictionary = {
	" ": [".....", ".....", ".....", ".....", ".....", ".....", ".....", "....."],
	"!": ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#..", "....."],
	'"': [".#.#.", ".#.#.", ".....", ".....", ".....", ".....", ".....", "....."],
	"#": [".#.#.", ".#.#.", "#####", ".#.#.", "#####", ".#.#.", ".#.#.", "....."],
	"%": ["##..#", "##..#", "...#.", "..#..", ".#...", "#..##", "#..##", "....."],
	"&": [".##..", "#..#.", "#.#..", ".#...", "#.#.#", "#..#.", ".##.#", "....."],
	"'": ["..#..", "..#..", ".....", ".....", ".....", ".....", ".....", "....."],
	"(": ["...#.", "..#..", ".#...", ".#...", ".#...", "..#..", "...#.", "....."],
	")": [".#...", "..#..", "...#.", "...#.", "...#.", "..#..", ".#...", "....."],
	"*": [".....", "#.#.#", ".###.", "#####", ".###.", "#.#.#", ".....", "....."],
	"+": [".....", "..#..", "..#..", "#####", "..#..", "..#..", ".....", "....."],
	",": [".....", ".....", ".....", ".....", ".....", ".##..", ".##..", ".#..."],
	"-": [".....", ".....", ".....", "#####", ".....", ".....", ".....", "....."],
	".": [".....", ".....", ".....", ".....", ".....", ".##..", ".##..", "....."],
	"/": ["....#", "....#", "...#.", "..#..", ".#...", "#....", "#....", "....."],
	"0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###.", "....."],
	"1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###.", "....."],
	"2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####", "....."],
	"3": ["#####", "...#.", "..#..", "...#.", "....#", "#...#", ".###.", "....."],
	"4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#.", "....."],
	"5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###.", "....."],
	"6": ["..##.", ".#...", "#....", "####.", "#...#", "#...#", ".###.", "....."],
	"7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#...", "....."],
	"8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###.", "....."],
	"9": [".###.", "#...#", "#...#", ".####", "....#", "...#.", ".##..", "....."],
	":": [".....", ".##..", ".##..", ".....", ".##..", ".##..", ".....", "....."],
	";": [".....", ".##..", ".##..", ".....", ".##..", ".##..", ".#...", "....."],
	"<": ["...#.", "..#..", ".#...", "#....", ".#...", "..#..", "...#.", "....."],
	"=": [".....", ".....", "#####", ".....", "#####", ".....", ".....", "....."],
	">": [".#...", "..#..", "...#.", "....#", "...#.", "..#..", ".#...", "....."],
	"?": [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#..", "....."],
	"@": [".###.", "#...#", "#.###", "#.#.#", "#.###", "#....", ".###.", "....."],
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#", "....."],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####.", "....."],
	"C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###.", "....."],
	"D": ["###..", "#..#.", "#...#", "#...#", "#...#", "#..#.", "###..", "....."],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####", "....."],
	"F": ["#####", "#....", "#....", "####.", "#....", "#....", "#....", "....."],
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###.", "....."],
	"H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#", "....."],
	"I": [".###.", "..#..", "..#..", "..#..", "..#..", "..#..", ".###.", "....."],
	"J": ["....#", "....#", "....#", "....#", "#...#", "#...#", ".###.", "....."],
	"K": ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#", "....."],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####", "....."],
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#", "....."],
	"N": ["#...#", "#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "....."],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.", "....."],
	"P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#....", "....."],
	"Q": [".###.", "#...#", "#...#", "#...#", "#.#.#", "#..#.", ".##.#", "....."],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#", "....."],
	"S": [".###.", "#...#", "#....", ".###.", "....#", "#...#", ".###.", "....."],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#..", "....."],
	"U": ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###.", "....."],
	"V": ["#...#", "#...#", "#...#", "#...#", "#...#", ".#.#.", "..#..", "....."],
	"W": ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#", "....."],
	"X": ["#...#", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "#...#", "....."],
	"Y": ["#...#", "#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "....."],
	"Z": ["#####", "....#", "...#.", "..#..", ".#...", "#....", "#####", "....."],
	"[": ["..###", "..#..", "..#..", "..#..", "..#..", "..#..", "..###", "....."],
	"]": ["###..", "..#..", "..#..", "..#..", "..#..", "..#..", "###..", "....."],
	"_": [".....", ".....", ".....", ".....", ".....", ".....", ".....", "#####"],
	"a": [".....", ".....", ".###.", "....#", ".####", "#...#", ".####", "....."],
	"b": ["#....", "#....", "####.", "#...#", "#...#", "#...#", "####.", "....."],
	"c": [".....", ".....", ".###.", "#....", "#....", "#...#", ".###.", "....."],
	"d": ["....#", "....#", ".####", "#...#", "#...#", "#...#", ".####", "....."],
	"e": [".....", ".....", ".###.", "#...#", "#####", "#....", ".###.", "....."],
	"f": ["..##.", ".#..#", ".#...", "####.", ".#...", ".#...", ".#...", "....."],
	"g": [".....", ".....", ".####", "#...#", "#...#", ".####", "....#", ".###."],
	"h": ["#....", "#....", "####.", "#...#", "#...#", "#...#", "#...#", "....."],
	"i": ["..#..", ".....", ".##..", "..#..", "..#..", "..#..", ".###.", "....."],
	"j": ["...#.", ".....", "..##.", "...#.", "...#.", "...#.", "#..#.", ".##.."],
	"k": ["#....", "#....", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "....."],
	"l": [".##..", "..#..", "..#..", "..#..", "..#..", "..#..", ".###.", "....."],
	"m": [".....", ".....", "##.#.", "#.#.#", "#.#.#", "#...#", "#...#", "....."],
	"n": [".....", ".....", "####.", "#...#", "#...#", "#...#", "#...#", "....."],
	"o": [".....", ".....", ".###.", "#...#", "#...#", "#...#", ".###.", "....."],
	"p": [".....", ".....", "####.", "#...#", "#...#", "####.", "#....", "#...."],
	"q": [".....", ".....", ".####", "#...#", "#...#", ".####", "....#", "....#"],
	"r": [".....", ".....", "#.##.", "##..#", "#....", "#....", "#....", "....."],
	"s": [".....", ".....", ".####", "#....", ".###.", "....#", "####.", "....."],
	"t": [".#...", ".#...", "####.", ".#...", ".#...", ".#..#", "..##.", "....."],
	"u": [".....", ".....", "#...#", "#...#", "#...#", "#...#", ".####", "....."],
	"v": [".....", ".....", "#...#", "#...#", "#...#", ".#.#.", "..#..", "....."],
	"w": [".....", ".....", "#...#", "#...#", "#.#.#", "#.#.#", ".#.#.", "....."],
	"x": [".....", ".....", "#...#", ".#.#.", "..#..", ".#.#.", "#...#", "....."],
	"y": [".....", ".....", "#...#", "#...#", "#...#", ".####", "....#", ".###."],
	"z": [".....", ".....", "#####", "...#.", "..#..", ".#...", "#####", "....."],
	"¿": ["#####", "#...#", "#...#", "#...#", "#...#", "#...#", "#####", "....."],
}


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
		var rows: Array = GLYPHS.get(ORDER[index], [])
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


## Whether [param letter] has been painted.
static func has_glyph(letter: String) -> bool:
	return GLYPHS.has(letter)


## How wide [param line] is once written, in pixels.
##
## The last glyph's trailing column is not counted, so a string measured this way
## is the ink rather than the ink plus a space.
static func width_of(line: String) -> int:
	if line.is_empty():
		return 0
	return line.length() * ADVANCE - (ADVANCE - CELL.x)
