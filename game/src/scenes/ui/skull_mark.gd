class_name SkullMark
extends RefCounted
## The skulls a player carries, drawn beside their name wherever it is written (decision 0056):
## red for a player who killed unprovoked, purple for one who betrayed their own party. Small and
## blocky, drawn a pixel at a time like the game's lettering, so it reads beside a name at any size
## the pixel interface draws.

const RED: Color = Color(0.86, 0.22, 0.18)
const PURPLE: Color = Color(0.64, 0.34, 0.88)
const OUTLINE: Color = Color(0.04, 0.03, 0.05)

## The skull, seven pixels square: a dome, two eyes, a jaw.
const SHAPE: Array[String] = [
	".#####.",
	"#######",
	"#..#..#",
	"#######",
	".#####.",
	".#.#.#.",
	".......",
]
## How wide one is drawn, with the space after it.
const WIDTH: float = 9.0


## Draws one skull of [param colour] with its top left at [param at].
static func draw_one(canvas: CanvasItem, at: Vector2, colour: Color) -> void:
	canvas.draw_rect(Rect2(at - Vector2.ONE, Vector2(9.0, 8.0)), OUTLINE, true)
	for row in SHAPE.size():
		var line: String = SHAPE[row]
		for column in line.length():
			if line[column] == "#":
				canvas.draw_rect(Rect2(at + Vector2(column, row), Vector2.ONE), colour, true)


## Draws whatever skulls [param skulls] says are carried (games of red in x, of purple in y),
## the first at [param at]. How wide they came to, nought for none.
static func draw(canvas: CanvasItem, at: Vector2, skulls: Vector2i) -> float:
	var width: float = 0.0
	if skulls.x > 0:
		draw_one(canvas, at, RED)
		width += WIDTH
	if skulls.y > 0:
		draw_one(canvas, at + Vector2(width, 0.0), PURPLE)
		width += WIDTH
	return width


## How wide the skulls [param skulls] says are carried are drawn.
static func width_of(skulls: Vector2i) -> float:
	return (WIDTH if skulls.x > 0 else 0.0) + (WIDTH if skulls.y > 0 else 0.0)
