class_name PartyPanel
extends Control
## Who goes down with you, and the way into the dark with others (decisions 0053 and 0054).
##
## A party is three, as the bible has it and the owner chose on 7 October 2026: the player, and
## two places for friends. Inviting them comes with a later milestone, so the panel says plainly
## that it is not here yet rather than offering a button that does nothing. What it does offer,
## online, is the way in: ENTER THE DARK TOGETHER seats the player in an instance with whoever
## else is down there. The main menu does the asking, on [signal enter_requested], and tells the
## panel what came of it.
##
## Opened over the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed
## Emitted when the player asks to go down among others.
signal enter_requested

## How many go down together.
const SIZE: int = 3

## The plate, centred on the screen, and one place in the party on it.
const PLATE: Rect2 = Rect2(200.0, 96.0, 560.0, 348.0)
const SLOT: Vector2 = Vector2(250.0, 44.0)

## Why nobody can be invited yet, wrapped to the plate as it is drawn.
const NOTE: String = (
	"Parties of three go down together. Inviting friends comes later; for now you go"
	+ " down alone, among whoever else is in the dark."
)

## The way in, offered while the game is online.
const ENTER: String = "ENTER THE DARK TOGETHER"

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.88)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_SLOT: Color = Color(0.1, 0.09, 0.11, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)

## What the panel says under the way in: that it is being found, or why it is closed.
var words: String = ""

var _asking: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Opens the panel.
func open() -> void:
	words = ""
	_asking = false
	visible = true
	queue_redraw()


## Closes the panel.
func close() -> void:
	visible = false
	closed.emit()


## Whether a friend can be invited now. Not until a later milestone.
func can_invite() -> bool:
	return false


## Whether the way into the dark with others is offered now: online, and not already asked.
func can_enter() -> bool:
	return Online.is_online() and not _asking


## Who is in each place: the player first, and nobody yet in the rest.
func members() -> Array[String]:
	var named: Array[String] = ["You"]
	for place in SIZE - 1:
		named.append("")
	return named


## Says [param text] under the way in, which is offered again.
func say(text: String) -> void:
	words = text
	_asking = false
	queue_redraw()


## Takes a key or button from the menu while the panel is open: back closes it, and choosing
## enters the dark with others when that is offered, or closes it when not.
func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _pressed(event, [&"ui_cancel", &"pause"]):
		close()
	elif _pressed(event, [&"ui_accept", &"interact"]):
		if Online.is_online():
			_enter()
		else:
			close()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if back_rect().has_point(click.position):
			close()
		elif Online.is_online() and enter_rect().has_point(click.position):
			_enter()


func _enter() -> void:
	if not can_enter():
		return
	_asking = true
	words = "Finding a way in..."
	queue_redraw()
	enter_requested.emit()


## The note on why nobody can be invited, in lines that fit inside the plate.
func note_lines() -> PackedStringArray:
	return PixelText.wrap(NOTE, int(PLATE.size.x) - 40)


## Where the note is drawn: its heading, and its lines under it.
func note_rect() -> Rect2:
	return Rect2(
		PLATE.position + Vector2(20.0, 160.0),
		Vector2(PLATE.size.x - 40.0, 26.0 + float(note_lines().size() * GlyphPainter.LINE_HEIGHT))
	)


## Where the way in is drawn: under the note.
func enter_rect() -> Rect2:
	return Rect2(Vector2(PLATE.position.x + 20.0, note_rect().end.y + 8.0), Vector2(300.0, 24.0))


## Where the way back is drawn.
func back_rect() -> Rect2:
	return Rect2(PLATE.position + Vector2(20.0, PLATE.size.y - 40.0), Vector2(80.0, 22.0))


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	PixelText.draw(self, "PARTY", PLATE.position + Vector2(20.0, 16.0), COLOUR_TEXT)
	var named: Array[String] = members()
	for place in named.size():
		var box: Rect2 = Rect2(
			(
				PLATE.position
				+ Vector2(
					20.0 + float(place % 2) * (SLOT.x + 20.0),
					48.0 + float(place / 2) * (SLOT.y + 10.0)
				)
			),
			SLOT
		)
		draw_rect(box, COLOUR_SLOT, true)
		var who: String = named[place]
		PixelText.draw(
			self,
			who if who != "" else "Empty",
			box.position + Vector2(12.0, 14.0),
			COLOUR_CHOSEN if place == 0 else COLOUR_FAINT
		)
	var note_at: Vector2 = note_rect().position
	PixelText.draw(self, "INVITE A FRIEND", note_at, COLOUR_FAINT)
	PixelText.draw_lines(self, note_lines(), note_at + Vector2(0.0, 26.0), COLOUR_TEXT)
	if Online.is_online():
		var way_in: Rect2 = enter_rect()
		draw_rect(way_in, COLOUR_SLOT, true)
		draw_rect(way_in, COLOUR_CHOSEN if can_enter() else COLOUR_FRAME, false, 2.0)
		PixelText.draw(self, ENTER, way_in.position + Vector2(10.0, 5.0), COLOUR_CHOSEN)
	if not words.is_empty():
		PixelText.draw(
			self, words, Vector2(PLATE.position.x + 20.0, enter_rect().end.y + 8.0), COLOUR_FAINT
		)
	var back: Rect2 = back_rect()
	PixelText.draw(self, "> Back", back.position + Vector2(0.0, 3.0), COLOUR_CHOSEN)


static func _pressed(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
