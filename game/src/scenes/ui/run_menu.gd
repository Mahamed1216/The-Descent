class_name RunMenu
extends Control
## The menu Escape opens during a run: go back to it, change the settings, or abandon it.
##
## It does not stop the dungeon. The game is PvPvE, and a floor shared with other parties
## cannot wait for one player to read a menu, so nothing here pauses anything: creatures
## go on hunting, fires go on burning, and a player standing in the menu is standing in
## the dark with their hands down. The floor takes control away while it is open, as it
## does for the pack.
##
## Abandoning is settled exactly as a death is ([RunOutcome]): only walking out through the
## gate or climbing out brings anything home. A run that could be left from a menu with
## its loot would make dying optional. So it asks first, and says what it costs.

## Emitted when the menu opens or closes, so the floor can take control away and give it
## back.
signal toggled(open: bool)
## Emitted when the player has confirmed that they give up the run.
signal abandon_confirmed

enum Entry { RESUME, SETTINGS, ABANDON }

const ENTRIES: Array[String] = ["RESUME", "SETTINGS", "ABANDON RUN"]

## The two answers to the question abandoning asks, the safe one first and chosen.
const ANSWERS: Array[String] = ["KEEP GOING", "ABANDON"]

## What abandoning costs, as the question puts it.
const WARNING: String = (
	"It is settled as a death: what you carry and wear is lost, and only your safe box"
	+ " comes home."
)

## Under the settings while in a run: the floor already built is drawn as it was built.
const SETTINGS_NOTE: String = "The view changes on the next floor down."

## The plate the menu is drawn on, and where its entries start inside it.
const PLATE: Rect2 = Rect2(280.0, 120.0, 400.0, 270.0)
const LIST_TOP: float = 84.0
const ROW: float = 30.0

const COLOUR_DIM: Color = Color(0.0, 0.0, 0.0, 0.6)
const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.92)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_WARNING: Color = Color(0.88, 0.42, 0.3, 1.0)

## Which floor the run is on, for the heading.
var floor_number: int = 1

var _selected: int = Entry.RESUME
## Whether the question abandoning asks is showing, and which answer is chosen.
var _confirming: bool = false
var _answer: int = 0

@onready var _settings: SettingsPanel = %Settings


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_settings.visible = false
	_settings.note = SETTINGS_NOTE
	_settings.closed.connect(queue_redraw)


## Opens the menu on its first entry.
func open() -> void:
	if visible:
		return
	_selected = Entry.RESUME
	_confirming = false
	_answer = 0
	visible = true
	queue_redraw()
	toggled.emit(true)


## Closes the menu, and the settings with it.
func close() -> void:
	if not visible:
		return
	if _settings.visible:
		_settings.close()
	_confirming = false
	visible = false
	toggled.emit(false)


func is_open() -> bool:
	return visible


## Whether the question abandoning asks is showing.
func is_confirming() -> bool:
	return _confirming


## Whether the settings are open over the menu.
func is_settings_open() -> bool:
	return _settings.visible


## The entry the keys would choose now.
func get_selected() -> int:
	return _selected


## The answer to the question abandoning asks that the keys would give now.
func get_answer() -> int:
	return _answer


## Does what [param entry] says.
func choose(entry: int) -> void:
	match entry:
		Entry.RESUME:
			close()
		Entry.SETTINGS:
			_settings.open()
		Entry.ABANDON:
			_confirming = true
			_answer = 0
	queue_redraw()


## Answers the question abandoning asks: [param give_up] or keep going.
func answer(give_up: bool) -> void:
	_confirming = false
	if give_up:
		close()
		abandon_confirmed.emit()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	# Everything, while open: the pack, the map and the player behind the menu get none of
	# it.
	get_viewport().set_input_as_handled()
	if _settings.visible:
		_settings.handle(event)
		return
	if _pressed(event, [&"ui_cancel", &"pause"]):
		if _confirming:
			answer(false)
		else:
			close()
	elif _pressed(event, [&"ui_up", &"move_up"]):
		_step(-1)
	elif _pressed(event, [&"ui_down", &"move_down"]):
		_step(1)
	elif _pressed(event, [&"ui_accept", &"interact"]):
		if _confirming:
			answer(_answer == 1)
		else:
			choose(_selected)
	queue_redraw()


func _step(by: int) -> void:
	if _confirming:
		_answer = wrapi(_answer + by, 0, ANSWERS.size())
	else:
		_selected = wrapi(_selected + by, 0, ENTRIES.size())


func _gui_input(event: InputEvent) -> void:
	if _settings.visible:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	var click: InputEventMouseButton = event as InputEventMouseButton
	var point: Vector2 = Vector2.INF
	if motion != null:
		point = motion.position
	elif click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		point = click.position
	if point == Vector2.INF:
		return
	var count: int = ANSWERS.size() if _confirming else ENTRIES.size()
	for index in count:
		if not row_rect(index).has_point(point):
			continue
		if _confirming:
			_answer = index
		else:
			_selected = index
		queue_redraw()
		if click != null:
			accept_event()
			if _confirming:
				answer(index == 1)
			else:
				choose(index)
		return


## Where row [param index] of whatever is showing is drawn.
func row_rect(index: int) -> Rect2:
	var top: float = LIST_TOP
	if _confirming:
		top += float(warning_lines().size() * GlyphPainter.LINE_HEIGHT)
	return Rect2(
		PLATE.position + Vector2(16.0, top + float(index) * ROW - 4.0),
		Vector2(PLATE.size.x - 32.0, ROW - 6.0)
	)


## What abandoning costs, in lines that fit the plate.
func warning_lines() -> PackedStringArray:
	return PixelText.wrap(WARNING, int(PLATE.size.x) - 40)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOUR_DIM, true)
	if _settings.visible:
		return
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	var at: Vector2 = PLATE.position + Vector2(20.0, 18.0)
	var names: Array[String] = ENTRIES
	var chosen: int = _selected
	if _confirming:
		PixelText.draw(self, "ABANDON THE RUN?", at, COLOUR_WARNING)
		PixelText.draw_lines(self, warning_lines(), at + Vector2(0.0, 32.0), COLOUR_TEXT)
		names = ANSWERS
		chosen = _answer
	else:
		PixelText.draw(self, "FLOOR %d" % floor_number, at, COLOUR_TEXT)
		PixelText.draw(self, "The dungeon does not wait.", at + Vector2(0.0, 26.0), COLOUR_FAINT)
	for index in names.size():
		var box: Rect2 = row_rect(index)
		var picked: bool = index == chosen
		var ink: Color = COLOUR_CHOSEN if picked else COLOUR_TEXT
		if _confirming and index == 1:
			ink = COLOUR_WARNING if picked else COLOUR_TEXT
		if picked:
			PixelText.draw(self, ">", box.position + Vector2(0.0, 4.0), ink)
		PixelText.draw(self, names[index], box.position + Vector2(16.0, 4.0), ink)
	PixelText.draw(
		self,
		"Enter to choose, Esc to go back",
		Vector2(PLATE.position.x + 20.0, PLATE.end.y - 28.0),
		COLOUR_FAINT
	)


## Whether [param event] presses any of [param actions].
static func _pressed(event: InputEvent, actions: Array[StringName]) -> bool:
	if event.is_echo():
		return false
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
