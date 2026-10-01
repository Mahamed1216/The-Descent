class_name PartyPanel
extends Control
## Who goes down with you.
##
## The party a run will one day be played by: the player, and three places for friends.
## Invitations cannot work yet. They need multiplayer: an account a friend can find, a
## service that knows who is online and holds the party together, and runs shared between
## machines. That is Phase 11 of the roadmap, after the chain testnet, and `CLAUDE.md`
## brings in the networking for it only once the single player game is stable. So the
## panel shows the party and says plainly why the invite is closed, rather than offering a
## button that does nothing.
##
## Opened over the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed

## How many go down together.
const SIZE: int = 4

## The plate, centred on the screen, and one place in the party on it.
const PLATE: Rect2 = Rect2(200.0, 96.0, 560.0, 348.0)
const SLOT: Vector2 = Vector2(250.0, 44.0)

## Why nobody can be invited yet, wrapped to the plate as it is drawn.
const NOTE: String = (
	"Parties arrive with multiplayer, which is not built yet. Until then you go down"
	+ " alone, and come back alone, or do not come back at all."
)

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.88)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_SLOT: Color = Color(0.1, 0.09, 0.11, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Opens the panel.
func open() -> void:
	visible = true
	queue_redraw()


## Closes the panel.
func close() -> void:
	visible = false
	closed.emit()


## Whether a friend can be invited now. Not until multiplayer exists.
func can_invite() -> bool:
	return false


## Who is in each place: the player first, and nobody yet in the rest.
func members() -> Array[String]:
	var named: Array[String] = ["You"]
	for place in SIZE - 1:
		named.append("")
	return named


## Takes a key or button from the menu while the panel is open. Anything that means back
## or choose closes it: the only thing to choose is to go back.
func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	for action: StringName in [&"ui_cancel", &"pause", &"ui_accept", &"interact"]:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			close()
			return


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if back_rect().has_point(click.position):
			close()


## The note on why nobody can be invited, in lines that fit inside the plate.
func note_lines() -> PackedStringArray:
	return PixelText.wrap(NOTE, int(PLATE.size.x) - 40)


## Where the note is drawn: its heading, and its lines under it.
func note_rect() -> Rect2:
	return Rect2(
		PLATE.position + Vector2(20.0, 170.0),
		Vector2(PLATE.size.x - 40.0, 26.0 + float(note_lines().size() * GlyphPainter.LINE_HEIGHT))
	)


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
	var back: Rect2 = back_rect()
	PixelText.draw(self, "> Back", back.position + Vector2(0.0, 3.0), COLOUR_CHOSEN)
