class_name HowToPlayPanel
extends Control
## How to play: the keys as the player has bound them, how the dark works, what a run is, what the
## camp offers, and the first lessons told on the floor, which can be turned off or told again
## (decision 0060).
##
## Written in the painted font on the same plate as the settings. The keys are read from the input
## map as they are drawn, so a key rebound in the settings is named right here at once. Opened over
## the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed

enum Page { KEYS, DARK, RUN, CAMP, HINTS }

const PAGES: Array[String] = ["KEYS", "THE DARK", "A RUN", "THE CAMP", "HINTS"]

## What the written pages say, a paragraph at a time. Placeholders the owner may reword.
const WORDS: Dictionary = {
	Page.DARK:
	[
		(
			"Nothing is lit unless something lights it: your torch, a brazier, a lamp on the"
			+ " wall. What is not lit is black, and black hides everything in it: creatures, loot,"
			+ " traps, other delvers."
		),
		(
			"Walls and shut doors stop sight. A dark room beyond an open door stays dark until"
			+ " light is brought into it, and a corridor is only as long as your light."
		),
		(
			"Light shows you too. A lit torch is seen from far off; out of the light, you are"
			+ " seen only up close. Creatures hunt by sound as well: running is louder than"
			+ " walking, and every swing and broken urn is heard."
		),
		"Some rare organs let you see a little way without light.",
	],
	Page.RUN:
	[
		(
			"Pack a bag at the camp and go down. Every floor is new, and the deeper it is, the"
			+ " better the finds and the worse what guards them."
		),
		(
			"Search chests, urns and bodies, and pick up what you find. Your pack holds only so"
			+ " much, and the heavier it is, the slower you go."
		),
		(
			"Each floor has a gate out, and most have stairs down. Through the gate, all you"
			+ " carry is yours, kept in your stash at the camp. Down the stairs, it all goes with"
			+ " you, still at risk."
		),
		(
			"Die, and what you carried down is lost, but for the safe box and what you bound or"
			+ " insured. Leaving a run from the menu is a death. Your stash is never at risk."
		),
		(
			"Online, other delvers share the floor, and the dark hides them as it hides you. Up"
			+ " to three can go down together as a party."
		),
	],
	Page.CAMP:
	[
		(
			"Your stash keeps everything you have brought home, and the quartermaster sells"
			+ " what a descent needs."
		),
		(
			"Gear wears as it is used, and can be repaired. Insure what you cannot bear to lose,"
			+ " bind what should come home even if you fall, broken, and dye what you wear."
		),
		(
			"The crucible crafts from recipe books, torn pages and what you bring home, and the"
			+ " re-roll bench reworks a piece of gear."
		),
		(
			"The Night Market trades with other players, for coin. Gold is the camp's own, and"
			+ " is never traded."
		),
	],
}

## The plate the panel is drawn on, centred on the screen, and where its lines start inside it.
const PLATE: Rect2 = Rect2(120.0, 20.0, 720.0, 500.0)
const LINES_TOP: float = 50.0
const ROW: float = 20.0

## What the line along the foot of the plate says. Each fits on one line.
const FOOT: String = "Left, right: turn the page. Up, down: read. Esc: back"
const FOOT_HINTS: String = "Up and down to choose, Enter to change, Esc to go back"

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.9)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_ROW: Color = Color(0.12, 0.11, 0.13, 1.0)

var _page: Page = Page.KEYS
## The first line shown, on a page longer than the plate.
var _scroll: int = 0
## The row the keys are on, on the hints page.
var _row: int = 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Opens the panel on its first page.
func open() -> void:
	_page = Page.KEYS
	_scroll = 0
	_row = 0
	visible = true
	queue_redraw()


## Closes the panel.
func close() -> void:
	visible = false
	closed.emit()


## The page showing.
func get_page() -> Page:
	return _page


## Turns to [param page].
func show_page(page: Page) -> void:
	_page = page
	_scroll = 0
	_row = 0
	queue_redraw()


## The lines of the page showing, each what it says on the left and, for a key or a setting, what
## it is on the right.
func lines() -> Array[Array]:
	match _page:
		Page.KEYS:
			return key_lines()
		Page.HINTS:
			return hint_lines()
		_:
			return _written(WORDS.get(_page, []))


## Every key, as bound now: moving, then each action a player may rebind, then the menu.
func key_lines() -> Array[Array]:
	var moves: PackedStringArray = PackedStringArray()
	for action: StringName in [&"move_up", &"move_left", &"move_down", &"move_right"]:
		moves.append(RunHud.key_label(action))
	var shown: Array[Array] = [["Move", " ".join(moves)]]
	for action in GameSettings.BINDABLE:
		if not String(action).begins_with("move_"):
			shown.append([GameSettings.ACTION_NAMES.get(action, String(action)), keys_of(action)])
	shown.append(["The menu", keys_of(&"pause")])
	shown.append(["", ""])
	shown.append(["Any key can be changed in SETTINGS, on the CONTROLS page.", ""])
	return shown


## The hints page: whether hints are told, telling them all again, and going back.
func hint_lines() -> Array[Array]:
	var settings: GameSettings = Settings.data
	return [
		["Hints on the floor", "On" if settings.hints_enabled else "Off"],
		[
			"Tell every hint again",
			"%d of %d told" % [settings.hints_seen.size(), HintBook.ALL.size()]
		],
		["Back", ""],
	]


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if event.is_echo() and not _is(event, [&"ui_up", &"ui_down", &"move_up", &"move_down"]):
		return
	if _is(event, [&"ui_cancel", &"pause"]):
		close()
	elif _is(event, [&"ui_left", &"move_left"]):
		show_page(wrapi(int(_page) - 1, 0, PAGES.size()) as Page)
	elif _is(event, [&"ui_right", &"move_right"]):
		show_page(wrapi(int(_page) + 1, 0, PAGES.size()) as Page)
	elif _is(event, [&"ui_up", &"move_up"]):
		_step(-1)
	elif _is(event, [&"ui_down", &"move_down"]):
		_step(1)
	elif _is(event, [&"ui_accept", &"interact"]):
		_activate()
	queue_redraw()


## How many lines the plate shows at once.
func capacity() -> int:
	return maxi(1, int(floorf((foot_position().y - 8.0 - (PLATE.position.y + LINES_TOP)) / ROW)))


## Where tab [param index] is drawn.
func tab_rect(index: int) -> Rect2:
	return Rect2(PLATE.position + Vector2(16.0 + float(index) * 136.0, 16.0), Vector2(128.0, 20.0))


## Where line [param index] of the page showing is drawn, or nowhere while it is scrolled out of
## view.
func line_rect(index: int) -> Rect2:
	if index < _scroll or index >= _scroll + capacity():
		return Rect2()
	return Rect2(
		PLATE.position + Vector2(12.0, LINES_TOP + float(index - _scroll) * ROW),
		Vector2(PLATE.size.x - 24.0, ROW - 2.0)
	)


## Where the line along the foot of the plate starts.
func foot_position() -> Vector2:
	return Vector2(PLATE.position.x + 16.0, PLATE.end.y - 26.0)


## Every key or button [param action] is on now, as a player would name them.
static func keys_of(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "not bound"
	var names: PackedStringArray = PackedStringArray()
	for event in InputMap.action_get_events(action):
		var named: String = RunHud.event_label(event)
		if named != "" and not names.has(named):
			names.append(named)
	return ", ".join(names) if not names.is_empty() else "not bound"


## Moves down the page by [param step]: the row chosen on the hints page, the lines read on the
## others.
func _step(step: int) -> void:
	if _page == Page.HINTS:
		_row = wrapi(_row + step, 0, hint_lines().size())
		return
	_scroll = clampi(_scroll + step, 0, maxi(0, lines().size() - capacity()))


## Does what the row chosen on the hints page is for.
func _activate() -> void:
	if _page != Page.HINTS:
		return
	match _row:
		0:
			var changed: GameSettings = GameSettings.from_dictionary(Settings.data.to_dictionary())
			changed.hints_enabled = not changed.hints_enabled
			Settings.change(changed)
		1:
			Settings.forget_hints()
		_:
			close()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	accept_event()
	if click.button_index == MOUSE_BUTTON_WHEEL_UP or click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if _page != Page.HINTS:
			_step(-1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		queue_redraw()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	for index in PAGES.size():
		if tab_rect(index).has_point(click.position):
			show_page(index as Page)
			return
	if _page != Page.HINTS:
		return
	for index in hint_lines().size():
		if line_rect(index).has_point(click.position):
			_row = index
			_activate()
			queue_redraw()
			return


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	for index in PAGES.size():
		var chosen: bool = index == int(_page)
		if chosen:
			draw_rect(tab_rect(index), COLOUR_ROW, true)
		PixelText.draw(
			self,
			PAGES[index],
			tab_rect(index).position + Vector2(6.0, 2.0),
			COLOUR_CHOSEN if chosen else COLOUR_FAINT
		)
	var shown: Array[Array] = lines()
	for index in shown.size():
		var box: Rect2 = line_rect(index)
		if box.size == Vector2.ZERO:
			continue
		var chosen: bool = _page == Page.HINTS and index == _row
		if chosen:
			draw_rect(box, COLOUR_ROW, true)
		var ink: Color = COLOUR_CHOSEN if chosen else COLOUR_TEXT
		PixelText.draw(self, str(shown[index][0]), box.position + Vector2(6.0, 2.0), ink)
		var value: String = str(shown[index][1])
		if value != "":
			var value_ink: Color = ink if _page == Page.HINTS else COLOUR_CHOSEN
			PixelText.draw_right(
				self, value, Vector2(box.end.x - 6.0, box.position.y + 2.0), value_ink
			)
	_draw_more_marks(shown.size())
	PixelText.draw(self, FOOT_HINTS if _page == Page.HINTS else FOOT, foot_position(), COLOUR_FAINT)


## A small mark at the right wherever more of the page is scrolled out of view, above or below.
func _draw_more_marks(count: int) -> void:
	var x: float = PLATE.end.x - 10.0
	var top: float = PLATE.position.y + LINES_TOP
	if _scroll > 0:
		draw_colored_polygon(
			PackedVector2Array(
				[Vector2(x, top - 6.0), Vector2(x - 4.0, top - 1.0), Vector2(x + 4.0, top - 1.0)]
			),
			COLOUR_FAINT
		)
	if _scroll + capacity() < count:
		var bottom: float = top + float(capacity()) * ROW
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(x, bottom + 4.0),
					Vector2(x - 4.0, bottom - 1.0),
					Vector2(x + 4.0, bottom - 1.0)
				]
			),
			COLOUR_FAINT
		)


## [param paragraphs] broken into lines that fit the plate, with a blank line between each.
static func _written(paragraphs: Array) -> Array[Array]:
	var shown: Array[Array] = []
	var width: int = int(PLATE.size.x) - 40
	for index in paragraphs.size():
		if index > 0:
			shown.append(["", ""])
		for line in PixelText.wrap(str(paragraphs[index]), width):
			shown.append([line, ""])
	return shown


static func _is(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action, true):
			return true
	return false
