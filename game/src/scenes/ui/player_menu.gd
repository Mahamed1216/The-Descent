class_name PlayerMenu
extends Control
## What a player may do about another they see, online (decisions 0056 and 0057). Right-click a
## player in sight, and a short menu opens where the click was:
## - invite them to the party;
## - mute them for the instance, or let them be heard again;
## - block them for good, so neither hears the other again;
## - report what they said, for somebody to read.
##
## The server decides each: whether they are near enough to be asked, and who they are.

## The player chose [param action] about the player shown as [param thing_id].
signal chosen(action: String, thing_id: int)

## The choices, in the order they are listed.
const CHOICES: Array[String] = ["invite", "mute", "block", "report"]
## One choice, beside the click.
const ROW: Vector2 = Vector2(176.0, 18.0)
## How near the click a player's head must be drawn to be the one meant, in screen pixels.
const PICK_RADIUS: float = 40.0

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.86)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38)

## Where the other players shown are kept, to pick the one right-clicked.
var things: SeenThings = null
## The players muted from here, by the id of what shows them, so the menu offers to unmute them.
var muted: Dictionary = {}

## The player the menu is for, by the id of what shows them, and where it opened; -1 for none.
var _for_id: int = -1
var _for_name: String = ""
var _at: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Whether the menu is open.
func is_open() -> bool:
	return _for_id != -1


## Shuts the menu.
func close() -> void:
	_for_id = -1
	queue_redraw()


## Takes a click before anything else does. Whether it took it.
func take(event: InputEvent) -> bool:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return false
	if click.button_index == MOUSE_BUTTON_RIGHT:
		_open_for(click.position)
		return is_open()
	if click.button_index != MOUSE_BUTTON_LEFT or not is_open():
		return false
	var id: int = _for_id
	var picked: int = -1
	for index in CHOICES.size():
		if row_rect(index).has_point(click.position):
			picked = index
	close()
	if picked != -1:
		var action: String = action_of(picked, id)
		if action == "mute":
			muted[id] = true
		elif action == "unmute":
			muted.erase(id)
		chosen.emit(action, id)
	return true


## What choice [param index] does for the player shown as [param id].
func action_of(index: int, id: int) -> String:
	var action: String = CHOICES[index]
	return "unmute" if action == "mute" and muted.has(id) else action


## How choice [param index] reads.
func label_of(index: int) -> String:
	return "%s %s" % [action_of(index, _for_id).capitalize(), _for_name.left(12)]


## Where choice [param index] is drawn: beside the click, and inside the screen.
func row_rect(index: int) -> Rect2:
	var at: Vector2 = _at + Vector2(8.0, -10.0)
	at.x = minf(at.x, size.x - ROW.x - 4.0)
	at.y = minf(at.y, size.y - ROW.y * float(CHOICES.size()) - 4.0)
	return Rect2(at + Vector2(0.0, ROW.y * float(index)), ROW)


## Opens the menu for the player whose head is drawn nearest [param at], if one is near enough.
func _open_for(at: Vector2) -> void:
	_for_id = -1
	if things == null:
		return
	var nearest: float = PICK_RADIUS
	for delver in things.delvers():
		var head: Vector2 = WorldView.to_screen(delver, delver.global_position, Vector2(0.0, -40.0))
		if head.distance_to(at) < nearest:
			nearest = head.distance_to(at)
			_for_id = things.id_of(delver)
			_for_name = delver.username
	_at = at
	queue_redraw()


func _draw() -> void:
	if not is_open():
		return
	for index in CHOICES.size():
		var row: Rect2 = row_rect(index)
		draw_rect(row, COLOUR_PLATE, true)
		draw_rect(row, COLOUR_FRAME, false, 1.0)
		PixelText.draw(self, label_of(index), row.position + Vector2(6.0, 1.0), COLOUR_CHOSEN)
