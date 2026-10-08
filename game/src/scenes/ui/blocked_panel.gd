class_name BlockedPanel
extends Control
## Whom the player has blocked (decision 0057), opened over the party page: each by name, to
## unblock. A blocked player and the player never hear or read each other in the dark, and cannot
## ask each other into a party. Blocking is done in the dark, by right-clicking a player in sight.

## Emitted when the panel is closed.
signal closed

## The plate, over the party page, and one name on it.
const PLATE: Rect2 = Rect2(260.0, 116.0, 440.0, 308.0)
const ROW: float = 22.0
## The most names shown; the rest wait until some are unblocked.
const MOST_SHOWN: int = 10

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.94)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)

## Whom the vault says the player has blocked: {"account_id", "username"} each.
var blocked: Array = []
## What the panel says under the names.
var words: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Opens the panel, and asks the vault whom the player has blocked.
func open() -> void:
	visible = true
	words = "Asking the vault..."
	queue_redraw()
	await refresh()
	words = "" if not blocked.is_empty() else "You have blocked nobody."
	queue_redraw()


## Closes the panel.
func close() -> void:
	visible = false
	closed.emit()


## Asks the vault whom the player has blocked.
func refresh() -> void:
	blocked = (await Online.blocked_players()).filter(
		func(row: Variant) -> bool: return row is Dictionary
	)
	queue_redraw()


## Takes a key from the menu while the panel is open: back closes it.
func handle(event: InputEvent) -> void:
	if event.is_echo():
		return
	for action: StringName in [&"ui_cancel", &"pause"]:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			close()
			return


## Where the name in row [param index] is drawn, and the way to unblock it.
func row_rect(index: int) -> Rect2:
	return Rect2(
		PLATE.position + Vector2(20.0, 48.0 + ROW * float(index)), Vector2(260.0, ROW - 4.0)
	)


func unblock_rect(index: int) -> Rect2:
	return Rect2(row_rect(index).position + Vector2(280.0, 0.0), Vector2(110.0, ROW - 4.0))


## Where the way back is drawn.
func back_rect() -> Rect2:
	return Rect2(PLATE.position + Vector2(20.0, PLATE.size.y - 40.0), Vector2(80.0, 22.0))


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if back_rect().has_point(click.position):
		close()
		return
	for index in mini(blocked.size(), MOST_SHOWN):
		if unblock_rect(index).has_point(click.position):
			_unblock(blocked[index])
			return


func _unblock(row: Dictionary) -> void:
	var refusal: String = await Online.unblock(str(row.get("account_id", "")))
	words = (
		"The vault refused."
		if not refusal.is_empty()
		else "%s is no longer blocked." % str(row.get("username", "")).left(16)
	)
	await refresh()


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	PixelText.draw(self, "BLOCKED", PLATE.position + Vector2(20.0, 16.0), COLOUR_TEXT)
	for index in mini(blocked.size(), MOST_SHOWN):
		var row: Dictionary = blocked[index]
		var name: String = str(row.get("username", "")).left(16)
		PixelText.draw(self, name, row_rect(index).position + Vector2(0.0, 2.0), COLOUR_TEXT)
		PixelText.draw(
			self, "[Unblock]", unblock_rect(index).position + Vector2(0.0, 2.0), COLOUR_CHOSEN
		)
	var under: float = 48.0 + ROW * float(mini(blocked.size(), MOST_SHOWN)) + 6.0
	if not words.is_empty():
		PixelText.draw(self, words, PLATE.position + Vector2(20.0, under), COLOUR_FAINT)
	PixelText.draw(self, "> Back", back_rect().position + Vector2(0.0, 3.0), COLOUR_CHOSEN)
