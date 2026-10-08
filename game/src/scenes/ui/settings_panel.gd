class_name SettingsPanel
extends Control
## The settings: the window and how the floor is drawn, the sound, the keys, talking: what chat
## hides, and voices; and privacy: whether crash reports and play statistics are sent, and having
## what was sent forgotten (decision 0063).
##
## Every change is made as it is chosen and saved at once, through [code]Settings[/code],
## so what a player sees is what they have. A key is rebound by choosing its action and
## pressing the new key; Escape gives up without changing it.
##
## Opened over the main menu, which hands it the keys while it is open.

## Emitted when the panel is closed.
signal closed

enum Tab { VIDEO, AUDIO, TALK, PRIVACY, CONTROLS }

const TABS: Array[String] = ["VIDEO", "AUDIO", "TALK", "PRIVACY", "CONTROLS"]

## The plate the panel is drawn on, centred on the screen and tall enough for every key,
## and where its rows start inside it.
const PLATE: Rect2 = Rect2(200.0, 20.0, 560.0, 500.0)
const ROWS_TOP: float = 50.0
const ROW: float = 22.0

## What the line along the foot of the plate says, and what it says while a key is waited
## for. Each fits on one line.
const HINT: String = "Arrows to move and change, Esc to go back"
const HINT_LISTENING: String = "Press the new key, Esc to keep the old"

## How much one press moves a volume.
const VOLUME_STEP: float = 0.1

const COLOUR_PLATE: Color = Color(0.03, 0.03, 0.04, 0.88)
const COLOUR_FRAME: Color = Color(0.52, 0.44, 0.3, 1.0)
const COLOUR_TEXT: Color = Color(0.82, 0.8, 0.76, 1.0)
const COLOUR_FAINT: Color = Color(0.55, 0.53, 0.5, 1.0)
const COLOUR_CHOSEN: Color = Color(0.95, 0.72, 0.38, 1.0)
const COLOUR_ROW: Color = Color(0.12, 0.11, 0.13, 1.0)

## A line under the rows, above the hint, for whoever opened the panel to add. The menu in
## a run says the view it changes arrives on the next floor.
var note: String = ""

var _tab: Tab = Tab.VIDEO
## The row the keys are on: nought is the row of tabs, and the rows follow.
var _row: int = 0
## The action waiting for its new key, or nothing.
var _listening: StringName = &""
## The first row shown. A tab with more rows than the plate holds scrolls, following the
## row the keys are on, and the wheel scrolls it too.
var _scroll: int = 0
## What became of the last request to forget what was sent.
var _forgotten: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


## Opens the panel on its first tab.
func open() -> void:
	_tab = Tab.VIDEO
	_row = 0
	_scroll = 0
	_listening = &""
	visible = true
	queue_redraw()


## Closes the panel.
func close() -> void:
	_listening = &""
	visible = false
	closed.emit()


## The tab showing.
func get_tab() -> Tab:
	return _tab


## Whether a key is being waited for.
func is_listening() -> bool:
	return _listening != &""


## The rows of the tab showing, each a name and what it is set to now, with the last row
## going back.
func rows() -> Array[Array]:
	var settings: GameSettings = Settings.data
	var shown: Array[Array] = []
	match _tab:
		Tab.VIDEO:
			shown.append(["Window", GameSettings.WINDOW_NAMES[settings.window_mode]])
			shown.append(["Vertical sync", "On" if settings.vsync else "Off"])
			shown.append(["Frame cap", _cap_name(settings.frame_cap)])
			shown.append(["Floor drawn in", "3D" if settings.view_3d else "2D"])
			shown.append(["Quality", GameSettings.QUALITY_NAMES[settings.quality]])
		Tab.AUDIO:
			shown.append(["Master", _percent(settings.master_volume)])
			shown.append(["Music", _percent(settings.music_volume)])
			shown.append(["Effects", _percent(settings.effects_volume)])
		Tab.CONTROLS:
			for action in GameSettings.BINDABLE:
				var keys: String = _keys_of(action)
				if action == _listening:
					keys = "press a key"
				shown.append([GameSettings.ACTION_NAMES.get(action, String(action)), keys])
			shown.append(["Reset keys to default", ""])
		Tab.PRIVACY:
			shown.append(["Crash reports and statistics", _consent_name()])
			shown.append(["Forget what was sent", _forgotten])
		Tab.TALK:
			shown.append(["Strong language", "Hidden" if settings.chat_strong_filter else "Shown"])
			shown.append(["Voices", "On" if settings.voice_enabled else "Off"])
			shown.append(["Voice volume", _percent(settings.voice_volume)])
			shown.append(["Microphone", settings.microphone.left(24)])
	shown.append(["Back", ""])
	return shown


## Takes a key or button from the menu while the panel is open.
func handle(event: InputEvent) -> void:
	if is_listening():
		_listen(event)
		return
	if event.is_echo():
		return
	if _is(event, [&"ui_cancel", &"pause"]):
		close()
	elif _is(event, [&"ui_up", &"move_up"]):
		_row = wrapi(_row - 1, 0, rows().size() + 1)
		_keep_row_in_view()
	elif _is(event, [&"ui_down", &"move_down"]):
		_row = wrapi(_row + 1, 0, rows().size() + 1)
		_keep_row_in_view()
	elif _is(event, [&"ui_left", &"move_left"]):
		_nudge(-1)
	elif _is(event, [&"ui_right", &"move_right"]):
		_nudge(1)
	elif _is(event, [&"ui_accept", &"interact"]):
		_activate()
	queue_redraw()


## How many rows the plate shows at once.
func capacity() -> int:
	return maxi(1, int(floorf((rows_limit() - (PLATE.position.y + ROWS_TOP)) / ROW)))


## Whether row [param index] of the tab showing is scrolled into view.
func is_row_shown(index: int) -> bool:
	return index >= _scroll and index < _scroll + capacity()


## Scrolls so the row the keys are on is shown; back to the top on the row of tabs.
func _keep_row_in_view() -> void:
	if _row == 0:
		_scroll = 0
		return
	var index: int = _row - 1
	_scroll = clampi(_scroll, index - capacity() + 1, index)


## Scrolls by [param by] rows, as far as there is to scroll.
func _scroll_by(by: int) -> void:
	_scroll = clampi(_scroll + by, 0, maxi(0, rows().size() - capacity()))


## Changes the setting on the row the keys are on by one step, or the tab on the tab row.
func _nudge(step: int) -> void:
	if _row == 0:
		_tab = wrapi(int(_tab) + step, 0, TABS.size()) as Tab
		_scroll = 0
		return
	var index: int = _row - 1
	if _tab == Tab.PRIVACY:
		if index == 0:
			Telemetry.answer(not Telemetry.is_consented())
		return
	var changed: GameSettings = GameSettings.from_dictionary(Settings.data.to_dictionary())
	match _tab:
		Tab.VIDEO:
			match index:
				0:
					changed.window_mode = (
						wrapi(int(changed.window_mode) + step, 0, GameSettings.WindowMode.size())
						as GameSettings.WindowMode
					)
				1:
					changed.vsync = not changed.vsync
				2:
					var at: int = GameSettings.FRAME_CAPS.find(changed.frame_cap)
					changed.frame_cap = GameSettings.FRAME_CAPS[wrapi(
						at + step, 0, GameSettings.FRAME_CAPS.size()
					)]
				3:
					changed.view_3d = not changed.view_3d
				4:
					changed.quality = (
						wrapi(int(changed.quality) + step, 0, GameSettings.Quality.size())
						as GameSettings.Quality
					)
				_:
					return
		Tab.AUDIO:
			var amount: float = VOLUME_STEP * float(step)
			match index:
				0:
					changed.master_volume = clampf(changed.master_volume + amount, 0.0, 1.0)
				1:
					changed.music_volume = clampf(changed.music_volume + amount, 0.0, 1.0)
				2:
					changed.effects_volume = clampf(changed.effects_volume + amount, 0.0, 1.0)
				_:
					return
		Tab.TALK:
			match index:
				0:
					changed.chat_strong_filter = not changed.chat_strong_filter
				1:
					changed.voice_enabled = not changed.voice_enabled
				2:
					changed.voice_volume = clampf(
						changed.voice_volume + VOLUME_STEP * float(step), 0.0, 1.0
					)
				3:
					changed.microphone = _next_microphone(changed.microphone, step)
				_:
					return
		_:
			return
	Settings.change(changed)


## Does what the row the keys are on is for.
func _activate() -> void:
	var shown: Array[Array] = rows()
	if _row == 0:
		return
	if _row == shown.size():
		close()
		return
	if _tab == Tab.PRIVACY and _row == 2:
		_forget()
		return
	if _tab == Tab.CONTROLS:
		var index: int = _row - 1
		if index < GameSettings.BINDABLE.size():
			_listening = GameSettings.BINDABLE[index]
		else:
			Settings.reset_bindings()
		return
	_nudge(1)


## Waits for the key or button that becomes the new one.
func _listen(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
			_listening = &""
		else:
			Settings.rebind(_listening, key)
			_listening = &""
		queue_redraw()
		return
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null and button.pressed:
		Settings.rebind(_listening, button)
		_listening = &""
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if is_listening():
		return
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_WHEEL_UP or click.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		accept_event()
		_scroll_by(-1 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		queue_redraw()
		return
	if click.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	for index in TABS.size():
		if tab_rect(index).has_point(click.position):
			_tab = index as Tab
			_row = 0
			_scroll = 0
			queue_redraw()
			return
	var shown: Array[Array] = rows()
	for index in shown.size():
		if row_rect(index).has_point(click.position):
			_row = index + 1
			_activate()
			queue_redraw()
			return


## Where tab [param index] is drawn.
func tab_rect(index: int) -> Rect2:
	return Rect2(PLATE.position + Vector2(16.0 + float(index) * 106.0, 16.0), Vector2(100.0, 20.0))


## Where row [param index] of the tab showing is drawn, or nowhere while it is scrolled
## out of view.
func row_rect(index: int) -> Rect2:
	if not is_row_shown(index):
		return Rect2()
	return Rect2(
		PLATE.position + Vector2(12.0, ROWS_TOP + float(index - _scroll) * ROW),
		Vector2(PLATE.size.x - 24.0, ROW - 2.0)
	)


func _draw() -> void:
	draw_rect(PLATE, COLOUR_PLATE, true)
	draw_rect(PLATE, COLOUR_FRAME, false, 2.0)
	for index in TABS.size():
		var chosen: bool = index == int(_tab)
		var box: Rect2 = tab_rect(index)
		if chosen and _row == 0:
			draw_rect(box, COLOUR_ROW, true)
		PixelText.draw(
			self,
			TABS[index],
			box.position + Vector2(6.0, 2.0),
			COLOUR_CHOSEN if chosen else COLOUR_FAINT
		)
	var shown: Array[Array] = rows()
	for index in shown.size():
		if not is_row_shown(index):
			continue
		var box: Rect2 = row_rect(index)
		var chosen: bool = _row == index + 1
		if chosen:
			draw_rect(box, COLOUR_ROW, true)
		var ink: Color = COLOUR_CHOSEN if chosen else COLOUR_TEXT
		PixelText.draw(self, str(shown[index][0]), box.position + Vector2(6.0, 2.0), ink)
		var value: String = str(shown[index][1])
		if value != "":
			PixelText.draw_right(self, value, Vector2(box.end.x - 6.0, box.position.y + 2.0), ink)
	_draw_scroll_marks(shown.size())
	if note != "":
		PixelText.draw(self, note, note_position(), COLOUR_FAINT)
	PixelText.draw(self, HINT_LISTENING if is_listening() else HINT, hint_position(), COLOUR_FAINT)


## A small mark at the right of the rows wherever more of them are scrolled out of view,
## above or below.
func _draw_scroll_marks(count: int) -> void:
	var x: float = PLATE.end.x - 10.0
	var top: float = PLATE.position.y + ROWS_TOP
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


## Where the line along the foot of the plate starts.
func hint_position() -> Vector2:
	return Vector2(PLATE.position.x + 16.0, PLATE.end.y - 26.0)


## Where the note starts, just above the hint.
func note_position() -> Vector2:
	return hint_position() - Vector2(0.0, 20.0)


## How far down the rows may reach before they would run into the note or the hint.
func rows_limit() -> float:
	return note_position().y if note != "" else hint_position().y


## Every key [param action] is on now, as the settings screen names them.
static func _keys_of(action: StringName) -> String:
	if not InputMap.has_action(action):
		return ""
	var names: PackedStringArray = PackedStringArray()
	for event in InputMap.action_get_events(action):
		names.append(GameSettings.describe_event(event))
	return ", ".join(names)


## Asks the service to forget everything this game sent, and says what became of it.
func _forget() -> void:
	if not Telemetry.available:
		_forgotten = "Nothing is sent"
		queue_redraw()
		return
	_forgotten = "Asking..."
	queue_redraw()
	_forgotten = "Forgotten" if await Telemetry.forget_sent() else "The server did not answer"
	queue_redraw()


## Whether crash reports and play statistics are sent, as the row says it.
static func _consent_name() -> String:
	match Settings.data.telemetry_consent:
		GameSettings.TelemetryConsent.YES:
			return "Sent"
		GameSettings.TelemetryConsent.NO:
			return "Not sent"
	return "Not asked"


## The microphone [param step] along from [param current] in this machine's list, round again.
static func _next_microphone(current: String, step: int) -> String:
	var microphones: PackedStringArray = AudioServer.get_input_device_list()
	if microphones.is_empty():
		return "Default"
	return microphones[wrapi(microphones.find(current) + step, 0, microphones.size())]


static func _cap_name(cap: int) -> String:
	return "No cap" if cap == 0 else "%d fps" % cap


static func _percent(volume: float) -> String:
	return "%d%%" % roundi(volume * 100.0)


static func _is(event: InputEvent, actions: Array[StringName]) -> bool:
	for action in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
