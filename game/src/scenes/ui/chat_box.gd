class_name ChatBox
extends Control
## What is said, online (decision 0057): the lines that reached the player, at the bottom left, and
## the line they are writing.
##
## - **Writing:** the chat key (Enter) opens a line; Enter says it, Escape gives it up. A line begun
##   with "/p " goes to the party wherever they are, anything else to whoever is near enough to
##   hear it. While a line is open the keys write into it and do nothing else.
## - **Reading:** a line names who said it when the player saw them or shares their party, and says
##   only "(unseen)" when the dark hid them. Lines fade after a while, and come back while a line
##   is being written.
## - **About a line:** while writing, right-click a line to mute or report whoever said it, or to
##   block them if they were seen.
## - **Strong language:** the milder words the instance server gave are hidden here too, if the
##   player chose it in the settings. The slurs never arrive.
## - **Speaking aloud:** while the voice key is held, a red mark and "Speaking" stand where a line
##   is written (decision 0058).

## The player said [param text], to those near or to their party.
signal spoke(text: String, party: bool)
## The player chose to mute, block or report whoever said line [param line_id].
signal line_chosen(action: String, line_id: int)
## A line was opened for writing, or closed.
signal toggled(open: bool)

## Where the lines sit: from the left edge, and the newest this far above the bottom, clear of
## the meters, the torch and the belt.
const LEFT: float = 12.0
const BOTTOM: float = 78.0
## How wide the lines are, and how many rows are shown, more while writing.
const WIDTH: int = 300
const SHOWN_ROWS: int = 6
const SHOWN_ROWS_WRITING: int = 10
## How many lines are kept.
const KEPT: int = 40
## How long a line stays before it fades, and how long it takes to fade, in seconds.
const FADE_AFTER: float = 12.0
const FADE_SECONDS: float = 2.0
const PARTY_PREFIX: String = "/p "
## The choices about a line, beside the click.
const MENU_ROW: Vector2 = Vector2(110.0, 18.0)

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.72)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.86, 0.84, 0.8)
const COLOUR_OWN: Color = Color(0.95, 0.86, 0.66)
const COLOUR_UNSEEN: Color = Color(0.55, 0.53, 0.5)
const COLOUR_PARTY: Color = Color(0.58, 0.8, 0.72)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38)
const COLOUR_SPEAKING: Color = Color(0.86, 0.22, 0.18)

## Each line kept, oldest first: {"id", "rows", "ink", "skulls", "named", "own", "age"}.
var lines: Array = []

## Whether the player is speaking aloud now.
var speaking: bool = false

var _open: bool = false
var _typed: String = ""
var _strong: ChatFilter = ChatFilter.new()
## Where each line shown was drawn, newest last: [Rect2, index into lines].
var _drawn: Array = []
## The line the choices are open for, by its index into lines, and where; -1 for none.
var _menu_for: int = -1
var _menu_at: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Whether a line is being written.
func is_open() -> bool:
	return _open


## Opens a line to write.
func open() -> void:
	_open = true
	_typed = ""
	_menu_for = -1
	toggled.emit(true)
	queue_redraw()


## Gives up the line being written.
func close() -> void:
	_open = false
	_typed = ""
	_menu_for = -1
	toggled.emit(false)
	queue_redraw()


## Shows that the player is speaking aloud, or has stopped.
func show_speaking(talking: bool) -> void:
	speaking = talking
	queue_redraw()


## What is being written.
func typed() -> String:
	return _typed


## Takes the milder words to hide, if the player chooses: anywhere in a word, and only whole.
func take_words(strong: Array, whole: Array) -> void:
	_strong = ChatFilter.new(strong, whole)


## Takes a line that reached the player, and answers its words as shown, for over the speaker's
## head.
func hear(line: Dictionary) -> String:
	var text: String = str(line.get("text", ""))
	if Settings.data.chat_strong_filter:
		text = _strong.clean(text)
	var named: bool = line.has("name")
	var own: bool = bool(line.get("own", false))
	var party: bool = str(line.get("ch", "")) == InstanceChat.PARTY
	var skulls: Vector2i = Vector2i(int(line.get("rs", 0)), int(line.get("ps", 0)))
	var name: String = str(line.get("name", "")).left(16)
	var said: String = "%s: %s" % [name, text] if named else "(unseen): %s" % text
	if party:
		said = "[party] " + said
	var ink: Color = COLOUR_TEXT
	if own:
		ink = COLOUR_OWN
	elif party:
		ink = COLOUR_PARTY
	elif not named:
		ink = COLOUR_UNSEEN
	var skull_width: float = SkullMark.width_of(skulls) if named else 0.0
	(
		lines
		. append(
			{
				"id": int(line.get("id", 0)),
				"rows": wrap_line(said, WIDTH - int(skull_width)),
				"ink": ink,
				"skulls": skulls if named else Vector2i.ZERO,
				"named": named,
				"own": own,
				"age": 0.0,
			}
		)
	)
	if lines.size() > KEPT:
		lines = lines.slice(lines.size() - KEPT)
	queue_redraw()
	return text


## [param text] broken into rows no wider than [param width] pixels: at spaces where it can be,
## and through a word too long for a row of its own.
static func wrap_line(text: String, width: int) -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	var most: int = maxi(1, width / GlyphPainter.ADVANCE)
	for row in PixelText.wrap(text, width):
		while row.length() > most:
			rows.append(row.left(most))
			row = row.substr(most)
		rows.append(row)
	return rows


func _process(delta: float) -> void:
	var fading: bool = false
	for line: Dictionary in lines:
		line["age"] = float(line["age"]) + delta
		fading = fading or float(line["age"]) < FADE_AFTER + FADE_SECONDS
	if fading or _open:
		queue_redraw()


## While a line is open, every key writes into it, before anything else hears it.
func _input(event: InputEvent) -> void:
	if not _open:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null:
		get_viewport().set_input_as_handled()
		if key.pressed:
			_write(key)
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and _choose(click):
		get_viewport().set_input_as_handled()


func _write(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_send()
			return
		KEY_ESCAPE:
			close()
			return
		KEY_BACKSPACE:
			_typed = _typed.left(_typed.length() - 1)
		_:
			if key.ctrl_pressed and key.keycode == KEY_V:
				_typed += DisplayServer.clipboard_get().replace("\n", " ")
			elif key.unicode >= 32 and not key.ctrl_pressed:
				_typed += char(key.unicode)
	_typed = _typed.left(ChatRules.LINE_LENGTH + PARTY_PREFIX.length())
	queue_redraw()


func _send() -> void:
	var text: String = _typed.strip_edges()
	var party: bool = text == PARTY_PREFIX.strip_edges() or text.begins_with(PARTY_PREFIX)
	if party:
		text = text.trim_prefix(PARTY_PREFIX.strip_edges()).strip_edges()
	close()
	if not text.is_empty():
		spoke.emit(text, party)


## A click while writing: right on a line opens the choices about it, left on a choice makes it.
## Whether the click was taken.
func _choose(click: InputEventMouseButton) -> bool:
	if click.button_index == MOUSE_BUTTON_RIGHT:
		_menu_for = -1
		for drawn: Array in _drawn:
			if (drawn[0] as Rect2).has_point(click.position) and not lines[drawn[1]]["own"]:
				_menu_for = drawn[1]
				_menu_at = click.position
		queue_redraw()
		return _menu_for != -1
	if click.button_index != MOUSE_BUTTON_LEFT or _menu_for == -1:
		return false
	var choices: Array[String] = choices_for(_menu_for)
	for index in choices.size():
		if menu_rect(index).has_point(click.position):
			line_chosen.emit(choices[index], int(lines[_menu_for]["id"]))
	_menu_for = -1
	queue_redraw()
	return true


## What may be done about line [param index]: whoever was never seen can only be muted and
## reported, since blocking would have to name them.
func choices_for(index: int) -> Array[String]:
	if bool(lines[index]["named"]):
		return ["mute", "block", "report"]
	return ["mute", "report"]


## Where choice [param index] about a line is drawn.
func menu_rect(index: int) -> Rect2:
	var at: Vector2 = _menu_at + Vector2(8.0, -10.0 + float(index) * MENU_ROW.y)
	at.x = minf(at.x, size.x - MENU_ROW.x - 4.0)
	return Rect2(at, MENU_ROW)


## Where the line being written is drawn.
func entry_rect() -> Rect2:
	return Rect2(Vector2(LEFT, size.y - BOTTOM), Vector2(float(WIDTH), 16.0))


func _draw() -> void:
	_drawn.clear()
	var rows: int = SHOWN_ROWS_WRITING if _open else SHOWN_ROWS
	var line_height: float = float(GlyphPainter.LINE_HEIGHT)
	var bottom: float = size.y - BOTTOM - (line_height + 4.0 if _open else 0.0)
	if _open:
		var plate: Rect2 = Rect2(
			LEFT - 4.0, bottom - line_height * float(rows) - 4.0, WIDTH + 8.0, 0.0
		)
		plate.end.y = entry_rect().end.y + 4.0
		draw_rect(plate, COLOUR_PLATE, true)
		draw_rect(plate, COLOUR_FRAME, false, 1.0)
		_draw_entry()
	var used: int = 0
	for index in range(lines.size() - 1, -1, -1):
		var line: Dictionary = lines[index]
		var fade: float = 1.0 if _open else _opacity(float(line["age"]))
		var line_rows: PackedStringArray = line["rows"]
		if fade <= 0.0 or used + line_rows.size() > rows:
			break
		used += line_rows.size()
		var top: float = bottom - line_height * float(used)
		_draw_line(line, Vector2(LEFT, top), fade)
		_drawn.append([Rect2(LEFT, top, WIDTH, line_height * float(line_rows.size())), index])
	if _open and _menu_for != -1:
		_draw_menu()
	if speaking and not _open:
		var at: Vector2 = entry_rect().position
		draw_circle(at + Vector2(5.0, 8.0), 4.0, COLOUR_SPEAKING)
		PixelText.draw(self, "Speaking", at + Vector2(14.0, 0.0), COLOUR_TEXT)


func _draw_line(line: Dictionary, at: Vector2, fade: float) -> void:
	var ink: Color = line["ink"]
	ink.a *= fade
	var skulls: Vector2i = line["skulls"]
	var used: float = 0.0
	if skulls != Vector2i.ZERO:
		used = SkullMark.draw(self, at + Vector2(0.0, 1.0), skulls)
	var rows: PackedStringArray = line["rows"]
	for row in rows.size():
		var left: float = used if row == 0 else 0.0
		PixelText.draw(
			self, rows[row], at + Vector2(left, float(row * GlyphPainter.LINE_HEIGHT)), ink
		)


func _draw_entry() -> void:
	var party: bool = _typed.begins_with(PARTY_PREFIX)
	var lead: String = "[party] " if party else "Say: "
	var shown: String = _typed.substr(PARTY_PREFIX.length()) if party else _typed
	var room: int = maxi(1, (WIDTH - PixelText.width_of(lead)) / GlyphPainter.ADVANCE - 1)
	var at: Vector2 = entry_rect().position
	var end: Vector2 = PixelText.draw(self, lead, at, COLOUR_PARTY if party else COLOUR_UNSEEN)
	var cursor: String = "_" if int(Time.get_ticks_msec() / 500) % 2 == 0 else " "
	PixelText.draw(self, shown.right(room) + cursor, end + Vector2(6.0, 0.0), COLOUR_TEXT)


func _draw_menu() -> void:
	var choices: Array[String] = choices_for(_menu_for)
	for index in choices.size():
		var row: Rect2 = menu_rect(index)
		draw_rect(row, COLOUR_PLATE, true)
		draw_rect(row, COLOUR_FRAME, false, 1.0)
		PixelText.draw(
			self, choices[index].capitalize(), row.position + Vector2(6.0, 1.0), COLOUR_CHOSEN
		)


func _opacity(age: float) -> float:
	return clampf(1.0 - (age - FADE_AFTER) / FADE_SECONDS, 0.0, 1.0)
