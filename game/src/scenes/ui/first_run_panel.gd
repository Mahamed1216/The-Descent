class_name FirstRunPanel
extends Control
## What a player of a beta build is asked before they go down, each once, in order:
## - the beta's terms, with the age they confirm, when the server has terms they have not accepted
##   (decision 0064);
## - an invite code, when the server lets in invited accounts only (decision 0064);
## - whether the game may send crash reports and play statistics (decision 0063).
##
## Escape answers nothing: the player can play offline, and is asked again before going down.
## Opened over the main menu, which hands it the keys while it is open. Drawn on the same plate as
## the other panels, in the painted font; the invite code is typed into a text box, so a code
## sent in a message can be pasted.

## Emitted when the panel is closed, answered or not.
signal closed

enum Step { TERMS, INVITE, TELEMETRY }

## The plate, centred, and where its words start.
const PLATE: Rect2 = Rect2(130.0, 90.0, 700.0, 340.0)
const TEXT_TOP: float = 64.0
const ROW: float = 20.0

## What each step says. Placeholders the owner may reword. {age} is the server's minimum age.
const TITLES: Dictionary = {
	Step.TERMS: "THE BETA'S TERMS",
	Step.INVITE: "BY INVITATION",
	Step.TELEMETRY: "HELP THE BETA",
}
const WORDS: Dictionary = {
	Step.TERMS:
	(
		"The closed beta is for invited players aged {age} or older. Its terms say what is expected"
		+ " of you, and its privacy notice what is kept about you and for how long. Both are drafts"
		+ " for now. READ opens them in your browser."
	),
	Step.INVITE: "The closed beta is by invitation. Type or paste the code you were given.",
	Step.TELEMETRY:
	(
		"May the game send crash reports and play statistics to our own server? They say how the"
		+ " game ran and how runs ended, and never your name, your account or what you own. They"
		+ " are kept ninety days, and SETTINGS, PRIVACY stops them or has them forgotten at any time."
	),
}

const FOOT: String = "Left, right: choose. Enter: answer. Esc: not now"

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.92)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_ROW: Color = Color(0.12, 0.11, 0.13, 1.0)
const COLOUR_WARN: Color = Color(0.86, 0.42, 0.32, 1.0)

var _steps: Array[Step] = []
var _choice: int = 0
## What the server said this account needs, as [method Online.door_status] answered.
var _status: Dictionary = {}
## What went wrong with the last answer, said under the words.
var _problem: String = ""
## Whether an answer is on its way to the server.
var _asking: bool = false
var _code: LineEdit = null


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Shut until something is to be asked, wherever it is made.
	visible = false
	_code = LineEdit.new()
	_code.name = "Code"
	_code.max_length = 40
	_code.placeholder_text = "XXXX-XXXX-XXXX-XXXX"
	_code.position = PLATE.position + Vector2(PLATE.size.x * 0.5 - 160.0, 150.0)
	_code.size = Vector2(320.0, 32.0)
	_code.visible = false
	_code.text_submitted.connect(func(_text: String) -> void: choose(0))
	add_child(_code)


## Whether anything is still to be asked, by what the server said in [param status] (empty when it
## could not be asked) and what this machine has not been told.
static func needed(status: Dictionary = {}) -> bool:
	return not _unanswered(status).is_empty()


## Opens on the first thing still to be asked, by [param status] as the server said it; nothing
## opens when all are answered.
func open(status: Dictionary = {}) -> void:
	_status = status
	_steps = _unanswered(status)
	if _steps.is_empty():
		return
	_choice = 0
	_problem = ""
	visible = true
	_show_step()


## Closes the panel, answering nothing more.
func close() -> void:
	visible = false
	_code.visible = false
	_code.release_focus()
	closed.emit()


## The step being asked, or -1 when none is.
func get_step() -> int:
	return int(_steps[0]) if not _steps.is_empty() else -1


## The choices the step being asked offers.
func choices() -> Array:
	match get_step():
		Step.TERMS:
			return ["I'M %d+, ACCEPT" % _age(), "READ THEM", "NOT NOW"]
		Step.INVITE:
			return ["LET ME IN", "NOT NOW"]
		Step.TELEMETRY:
			return ["YES, SEND THEM", "NO THANKS"]
	return []


## What went wrong with the last answer, or nothing.
func get_problem() -> String:
	return _problem


## The invite code typed so far.
func get_code() -> String:
	return _code.text


## Types [param code] into the invite box, as a player would.
func type_code(code: String) -> void:
	_code.text = code


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if event.is_echo() or _asking:
		return
	if _is(event, [&"ui_cancel", &"pause"]):
		close()
	elif _is(event, [&"ui_left", &"move_left", &"ui_up", &"move_up"]):
		_choice = wrapi(_choice - 1, 0, choices().size())
	elif _is(event, [&"ui_right", &"move_right", &"ui_down", &"move_down"]):
		_choice = wrapi(_choice + 1, 0, choices().size())
	elif _is(event, [&"ui_accept", &"interact"]):
		choose(_choice)
	queue_redraw()


## Answers the step being asked with choice [param index]. The last choice of every step but the
## last is "not now", which closes the panel and answers nothing.
func choose(index: int) -> void:
	if _asking:
		return
	match get_step():
		Step.TERMS:
			match index:
				0:
					_begin_asking()
					_finish_asking(await Online.accept_terms(str(_status.get("terms_version", ""))))
				1:
					_open_page(str(_status.get("terms_url", "")))
					_open_page(str(_status.get("privacy_url", "")))
				_:
					close()
		Step.INVITE:
			if index == 0:
				_begin_asking()
				_finish_asking(await Online.redeem_invite(_code.text.strip_edges()))
			else:
				close()
		Step.TELEMETRY:
			Telemetry.answer(index == 0)
			_next()
	queue_redraw()


## Where choice [param index] is drawn.
func choice_rect(index: int) -> Rect2:
	var count: int = maxi(1, choices().size())
	var gap: float = 24.0
	var width: float = (PLATE.size.x - 48.0 - gap * float(count - 1)) / float(count)
	var left: float = PLATE.position.x + 24.0 + float(index) * (width + gap)
	return Rect2(left, PLATE.end.y - 84.0, width, 28.0)


## An answer is on its way to the server: nothing more is taken until it comes back.
func _begin_asking() -> void:
	_asking = true
	_problem = ""
	queue_redraw()


## The server answered: on to the next step, or [param refusal] said under the words.
func _finish_asking(refusal: String) -> void:
	_asking = false
	if refusal.is_empty():
		_next()
		return
	_problem = _say_refusal(refusal)


func _next() -> void:
	_steps.pop_front()
	_choice = 0
	_problem = ""
	if _steps.is_empty():
		close()
		return
	_show_step()


func _show_step() -> void:
	var inviting: bool = get_step() == Step.INVITE
	_code.visible = inviting
	if inviting:
		_code.grab_focus.call_deferred()
	queue_redraw()


## Opens a page of the server's in the player's browser: only the server's own pages.
func _open_page(url: String) -> void:
	if not GameApi.base_url.is_empty() and url.begins_with(GameApi.base_url + "/"):
		OS.shell_open(url)


func _age() -> int:
	return int(_status.get("minimum_age", 18))


static func _say_refusal(refusal: String) -> String:
	match refusal:
		"invalid_code":
			return "That code was not accepted. Check it, or ask for another."
		"terms_changed":
			return "The terms changed while you read them. Open the menu again."
		"unreachable":
			return "The server did not answer. Try again in a moment."
	return "That did not work (%s)." % refusal


static func _unanswered(status: Dictionary) -> Array[Step]:
	var steps: Array[Step] = []
	var needs: PackedStringArray = Online.door_needs(status)
	if needs.has("terms"):
		steps.append(Step.TERMS)
	if needs.has("invite"):
		steps.append(Step.INVITE)
	if Telemetry.available and not Telemetry.is_asked():
		steps.append(Step.TELEMETRY)
	return steps


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	for index in choices().size():
		if choice_rect(index).has_point(click.position):
			_choice = index
			choose(index)
			return


func _draw() -> void:
	if _steps.is_empty():
		return
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	var step: int = get_step()
	var title: String = str(TITLES.get(step, ""))
	var centre: float = PLATE.get_center().x
	PixelText.draw(
		self,
		title,
		Vector2(centre - float(PixelText.width_of(title)) * 0.5, PLATE.position.y + 24.0),
		COLOUR_CHOSEN
	)
	var words: String = str(WORDS.get(step, "")).replace("{age}", str(_age()))
	var lines: PackedStringArray = PixelText.wrap(words, int(PLATE.size.x) - 48)
	for index in lines.size():
		PixelText.draw(
			self,
			lines[index],
			PLATE.position + Vector2(24.0, TEXT_TOP + float(index) * ROW),
			COLOUR_TEXT
		)
	if _asking or not _problem.is_empty():
		var said: String = "Asking the server..." if _asking else _problem
		PixelText.draw(
			self,
			said,
			Vector2(centre - float(PixelText.width_of(said)) * 0.5, PLATE.end.y - 116.0),
			COLOUR_FAINT if _asking else COLOUR_WARN
		)
	_draw_choices()
	PixelText.draw(self, FOOT, Vector2(PLATE.position.x + 24.0, PLATE.end.y - 32.0), COLOUR_FAINT)


func _draw_choices() -> void:
	var offered: Array = choices()
	for index in offered.size():
		var box: Rect2 = choice_rect(index)
		var chosen: bool = index == _choice
		draw_rect(box, COLOUR_ROW if chosen else Color(0, 0, 0, 0), true)
		draw_rect(box, COLOUR_CHOSEN if chosen else COLOUR_FAINT, false, 1.0)
		var text: String = str(offered[index])
		PixelText.draw(
			self,
			text,
			Vector2(
				box.get_center().x - float(PixelText.width_of(text)) * 0.5, box.position.y + 6.0
			),
			COLOUR_CHOSEN if chosen else COLOUR_TEXT
		)


static func _is(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
