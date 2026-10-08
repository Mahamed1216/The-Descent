class_name Nameplates
extends Control
## The names of other players in sight, written over their heads with the skulls they carry
## (decision 0056), and what each just said, over the name for five seconds (decision 0057). Only
## of those the instance server shows this player, which are only those this player can see: a
## name or a line is never written over darkness, so neither gives away a player the dark hides.
## What the player says themselves is written over their own head. A player in sight speaking aloud
## has a mark beside their name (decision 0058).

## How far above a player's feet their name is written, in the plane's pixels.
const ABOVE: float = 78.0
## How wide a line over a head may be before it wraps, in pixels.
const SAID_WIDTH: int = 216
## What the player's own line is kept under.
const OWN: int = -1

const COLOUR_NAME: Color = Color(0.86, 0.84, 0.8)
const COLOUR_SAID: Color = Color(0.95, 0.92, 0.84)
const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.72)

## Where the other players shown are kept.
var things: SeenThings = null
## The player's own delver, for their own lines.
var own: Node2D = null
## What each player in sight said last, by the id of what shows them, or [constant OWN]:
## {"rows", "left"}.
var said: Dictionary = {}
## The players in sight speaking aloud now, by the id of what shows them.
var speaking: Array[int] = []

## Where the lines drawn this frame stand, so one over another's is lifted clear of it.
var _plates: Array[Rect2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Writes [param text] over the head of the player shown as [param id] for five seconds.
func show_said(id: int, text: String) -> void:
	said[id] = {"rows": ChatBox.wrap_line(text, SAID_WIDTH), "left": ChatRules.SHOWN_SECONDS}


func _process(delta: float) -> void:
	for id: int in said.keys():
		said[id]["left"] = float(said[id]["left"]) - delta
		if float(said[id]["left"]) <= 0.0:
			said.erase(id)
	queue_redraw()


func _draw() -> void:
	_plates.clear()
	if own != null and is_instance_valid(own) and said.has(OWN):
		# Where it would be over a name, though the player's own is not written: clear of the names
		# of those beside them.
		var own_head: Vector2 = WorldView.to_screen(own, own.global_position, Vector2(0.0, -ABOVE))
		_draw_said(
			said[OWN]["rows"], own_head - Vector2(0.0, float(GlyphPainter.LINE_HEIGHT) + 2.0)
		)
	if things == null:
		return
	for delver in things.delvers():
		if not delver.is_visible_in_tree():
			continue
		var name: String = delver.username
		var skulls: Vector2i = delver.skulls
		var width: float = float(PixelText.width_of(name)) + SkullMark.width_of(skulls)
		var head: Vector2 = WorldView.to_screen(
			delver, delver.global_position, Vector2(0.0, -ABOVE)
		)
		var at: Vector2 = head - Vector2(width * 0.5, 0.0)
		var used: float = SkullMark.draw(self, at + Vector2(0.0, 1.0), skulls)
		var end: Vector2 = PixelText.draw(self, name, at + Vector2(used, 0.0), COLOUR_NAME)
		var id: int = things.id_of(delver)
		if speaking.has(id):
			_draw_speaking(end + Vector2(5.0, 0.0))
		if said.has(id):
			_draw_said(said[id]["rows"], head - Vector2(0.0, float(GlyphPainter.LINE_HEIGHT) + 2.0))


## The mark of a player speaking aloud: a voice's three bars, at [param at].
func _draw_speaking(at: Vector2) -> void:
	for bar in 3:
		var tall: float = [6.0, 12.0, 8.0][bar]
		draw_rect(
			Rect2(at + Vector2(float(bar) * 4.0, 13.0 - tall), Vector2(2.0, tall)), COLOUR_SAID
		)


## Writes [param rows] centred over [param bottom], the last row there, on a dark plate; lifted
## above any line already drawn that it would cover, as when two beside each other both speak.
func _draw_said(rows: PackedStringArray, bottom: Vector2) -> void:
	var line: float = float(GlyphPainter.LINE_HEIGHT)
	var widest: float = 0.0
	for row in rows:
		widest = maxf(widest, float(PixelText.width_of(row)))
	var top: float = bottom.y - line * float(rows.size() - 1)
	var plate: Rect2 = Rect2(bottom.x - widest * 0.5, top, widest, line * float(rows.size()))
	plate = plate.grow_individual(4.0, 2.0, 4.0, 0.0)
	for placed in _plates:
		if plate.intersects(placed):
			plate.position.y = placed.position.y - plate.size.y - 2.0
			top = plate.position.y + 2.0
	_plates.append(plate)
	draw_rect(plate, COLOUR_PLATE, true)
	for index in rows.size():
		var left: float = bottom.x - float(PixelText.width_of(rows[index])) * 0.5
		PixelText.draw(
			self, rows[index], Vector2(left, top + line * float(index)).round(), COLOUR_SAID
		)
