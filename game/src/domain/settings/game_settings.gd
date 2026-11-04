class_name GameSettings
extends RefCounted
## How the player likes the game: the window, the frame rate, how the floor is drawn, how
## loud it is, which keys do what, what chat hides, how voices are heard and spoken, and
## which of the first lessons have been told.
##
## Plain data with rules for reading it back. Applying it to the engine is the
## [code]Settings[/code] autoload's job, so these rules can be tested without a window,
## and a settings file written by hand, or by an older build, can never put a value the
## game cannot use into it.

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
enum Quality { LOW, MEDIUM, HIGH }
## Whether the player has said the game may send crash reports and play statistics (decision 0063).
## Nothing is sent until they say yes.
enum TelemetryConsent { UNASKED, YES, NO }

## Names for [enum WindowMode] and [enum Quality], for the settings screen.
const WINDOW_NAMES: Array[String] = ["Windowed", "Borderless", "Fullscreen"]
const QUALITY_NAMES: Array[String] = ["Low", "Medium", "High"]

## The frame rates a player may cap the game at. Nought is no cap.
const FRAME_CAPS: Array[int] = [0, 30, 60, 120, 144]

## Every action a player may put on another key, in the order the settings screen lists
## them, with what it calls each one. Debug keys and the pack's own keys are not here.
const BINDABLE: Array[StringName] = [
	&"move_up",
	&"move_down",
	&"move_left",
	&"move_right",
	&"sprint",
	&"dodge",
	&"attack",
	&"block",
	&"interact",
	&"drink",
	&"climb",
	&"drop_item",
	&"torch_toggle",
	&"torch_drop",
	&"inventory",
	&"map",
	&"show_labels",
	&"lock_on",
	&"spell_next",
	&"spell_previous",
	&"meditate",
	&"chat",
	&"voice",
	&"quick_1",
	&"quick_2",
	&"quick_3",
	&"quick_4",
]
const ACTION_NAMES: Dictionary = {
	&"move_up": "Move up",
	&"move_down": "Move down",
	&"move_left": "Move left",
	&"move_right": "Move right",
	&"sprint": "Sprint",
	&"dodge": "Dodge",
	&"attack": "Attack",
	&"block": "Block",
	&"interact": "Use",
	&"drink": "Drink draught",
	&"climb": "Climb rope",
	&"drop_item": "Drop item",
	&"torch_toggle": "Light or douse torch",
	&"torch_drop": "Set down torch",
	&"inventory": "Pack",
	&"map": "Map",
	&"show_labels": "Show names",
	&"lock_on": "Lock on",
	&"spell_next": "Next spell",
	&"spell_previous": "Previous spell",
	&"meditate": "Meditate (hold)",
	&"chat": "Chat",
	&"voice": "Speak aloud (hold)",
	&"quick_1": "Belt slot 1",
	&"quick_2": "Belt slot 2",
	&"quick_3": "Belt slot 3",
	&"quick_4": "Belt slot 4",
}

## How many slots the belt has, the key that uses each, and what each holds until the
## player changes it: the kind of item the key uses, by item id, or nothing.
const BELT_SIZE: int = 4
const BELT_KEYS: Array[StringName] = [&"quick_1", &"quick_2", &"quick_3", &"quick_4"]
const DEFAULT_BELT: Array[StringName] = [&"healing_draught", &"climbing_rope", &"", &""]

var window_mode: WindowMode = WindowMode.WINDOWED
var vsync: bool = true
## The frame rate cap, one of [constant FRAME_CAPS].
var frame_cap: int = 0
## Whether floors are drawn in 3D, or in 2D.
var view_3d: bool = true
var quality: Quality = Quality.HIGH
var master_volume: float = 1.0
var music_volume: float = 0.8
var effects_volume: float = 0.9

## Keys the player has chosen, by action, as [method event_to_data] writes them. An action
## that is not here keeps the key the game ships with.
var bindings: Dictionary = {}

## What each belt slot's key uses, by item id: the first of that kind in the pack. A
## shortcut rather than a container, so it is the player's preference like a key is, and
## nothing about it is anything the game has to trust.
var belt: Array[StringName] = DEFAULT_BELT.duplicate()

## Whether chat hides the milder words too, as well as the slurs it hides from everybody
## (decision 0057). On until the player turns it off.
var chat_strong_filter: bool = true
## Whether voices are heard, and the voice key speaks (decision 0058); how loud voices are; and the
## microphone spoken into, by the name the sound system gives it.
var voice_enabled: bool = true
var voice_volume: float = 1.0
var microphone: String = "Default"

## Whether the first lessons are told on the floor (decision 0060), and which have been: a hint
## is told once, ever, on this machine. How the player likes to be taught, like a key they chose,
## so nothing about it is anything the game has to trust.
var hints_enabled: bool = true
var hints_seen: Array[StringName] = []

## Whether crash reports and play statistics may be sent (decision 0063). Unasked until the player
## answers, which is no as far as sending goes.
var telemetry_consent: TelemetryConsent = TelemetryConsent.UNASKED


## Everything, as plain values for a settings file.
func to_dictionary() -> Dictionary:
	return {
		"window_mode": int(window_mode),
		"vsync": vsync,
		"frame_cap": frame_cap,
		"view_3d": view_3d,
		"quality": int(quality),
		"master_volume": master_volume,
		"music_volume": music_volume,
		"effects_volume": effects_volume,
		"bindings": bindings.duplicate(true),
		"belt": Array(belt).map(func(id: StringName) -> String: return String(id)),
		"chat_strong_filter": chat_strong_filter,
		"voice_enabled": voice_enabled,
		"voice_volume": voice_volume,
		"microphone": microphone,
		"hints_enabled": hints_enabled,
		"hints_seen": Array(hints_seen).map(func(id: StringName) -> String: return String(id)),
		"telemetry_consent": int(telemetry_consent),
	}


## Settings read back from [param data], keeping the default for anything missing or out of
## range, and dropping any binding for an action a player may not rebind.
static func from_dictionary(data: Dictionary) -> GameSettings:
	var settings: GameSettings = GameSettings.new()
	settings.window_mode = (
		clampi(_whole(data.get("window_mode"), settings.window_mode), 0, WindowMode.size() - 1)
		as WindowMode
	)
	settings.vsync = _flag(data.get("vsync"), settings.vsync)
	var cap: int = _whole(data.get("frame_cap"), settings.frame_cap)
	settings.frame_cap = cap if FRAME_CAPS.has(cap) else 0
	settings.view_3d = _flag(data.get("view_3d"), settings.view_3d)
	settings.quality = (
		clampi(_whole(data.get("quality"), settings.quality), 0, Quality.size() - 1) as Quality
	)
	settings.master_volume = clampf(_fraction(data.get("master_volume"), 1.0), 0.0, 1.0)
	settings.music_volume = clampf(_fraction(data.get("music_volume"), 0.8), 0.0, 1.0)
	settings.effects_volume = clampf(_fraction(data.get("effects_volume"), 0.9), 0.0, 1.0)
	settings.chat_strong_filter = _flag(data.get("chat_strong_filter"), true)
	settings.voice_enabled = _flag(data.get("voice_enabled"), true)
	settings.voice_volume = clampf(_fraction(data.get("voice_volume"), 1.0), 0.0, 1.0)
	var named: Variant = data.get("microphone")
	settings.microphone = str(named).left(200) if named is String and named != "" else "Default"
	settings.hints_enabled = _flag(data.get("hints_enabled"), true)
	# Anything a file says that is not one of the three answers is no answer at all: asked again.
	var consent: int = _whole(data.get("telemetry_consent"), TelemetryConsent.UNASKED)
	settings.telemetry_consent = (
		consent as TelemetryConsent
		if consent >= 0 and consent < TelemetryConsent.size()
		else TelemetryConsent.UNASKED
	)
	var seen: Variant = data.get("hints_seen")
	if seen is Array:
		# Only hints the game has, each once: a hand-written file can name nothing else.
		for id: Variant in seen:
			var hint: StringName = StringName(id) if id is String else &""
			if HintBook.ALL.has(hint) and not settings.hints_seen.has(hint):
				settings.hints_seen.append(hint)
	var saved: Variant = data.get("bindings", {})
	if saved is Dictionary:
		for action: Variant in (saved as Dictionary).keys():
			var events: Variant = (saved as Dictionary)[action]
			if BINDABLE.has(StringName(str(action))) and events is Array:
				var kept: Array = []
				for event: Variant in events:
					var read: InputEvent = event_from_data(event) if event is Dictionary else null
					# Kept as it would be written, so a file's 84.0 comes back as 84.
					if read != null:
						kept.append(event_to_data(read))
				if not kept.is_empty():
					settings.bindings[StringName(str(action))] = kept
	var saved_belt: Variant = data.get("belt")
	if saved_belt is Array:
		var slots: Array = saved_belt
		for index in BELT_SIZE:
			var kind: Variant = slots[index] if index < slots.size() else ""
			settings.belt[index] = StringName(kind) if kind is String else &""
	return settings


## [param event], a key or a mouse button, as plain values; empty for anything else.
static func event_to_data(event: InputEvent) -> Dictionary:
	var key: InputEventKey = event as InputEventKey
	if key != null:
		var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return {"key": code}
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		return {"mouse": int(button.button_index)}
	return {}


## The key or mouse button [param data] names, or null for anything it cannot be.
static func event_from_data(data: Dictionary) -> InputEvent:
	if data.has("key"):
		var code: int = _whole(data["key"], 0)
		if code <= 0:
			return null
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = code as Key
		return key
	if data.has("mouse"):
		var index: int = _whole(data["mouse"], 0)
		if index <= 0 or index > 9:
			return null
		var button: InputEventMouseButton = InputEventMouseButton.new()
		button.button_index = index as MouseButton
		return button
	return null


## What the settings screen calls [param event]: a key's name, or which mouse button.
static func describe_event(event: InputEvent) -> String:
	var key: InputEventKey = event as InputEventKey
	if key != null:
		var code: Key = key.keycode
		if key.physical_keycode != KEY_NONE:
			code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
		return OS.get_keycode_string(code)
	var button: InputEventMouseButton = event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				return "Left mouse"
			MOUSE_BUTTON_RIGHT:
				return "Right mouse"
			MOUSE_BUTTON_MIDDLE:
				return "Middle mouse"
			_:
				return "Mouse %d" % int(button.button_index)
	return "?"


## [param value] as a whole number if it is a number at all, or [param fallback]. A
## settings file is JSON, which writes every number as a fraction.
static func _whole(value: Variant, fallback: int) -> int:
	return int(value) if value is int or value is float else fallback


## [param value] as a number if it is one, or [param fallback].
static func _fraction(value: Variant, fallback: float) -> float:
	return float(value) if value is int or value is float else fallback


## [param value] if it is true or false, or [param fallback].
static func _flag(value: Variant, fallback: bool) -> bool:
	return bool(value) if value is bool else fallback
