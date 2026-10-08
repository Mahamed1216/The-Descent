extends Node
## The player's settings: read at start, applied to the engine, and saved whenever they
## change.
##
## Registered as the [code]Settings[/code] autoload. What the settings are is
## [GameSettings]; this only reads and writes them and makes them true: the window, the
## frame rate, how the floor is drawn, the sound, and the keys.
##
## Kept beside the saves, through [code]SaveService.save_dir[/code], so the test runner
## and the capture tools read and write settings of their own and never the player's.
##
## A key the player chooses replaces the one the game ships with for that action, and the
## screens that name keys ask the input map, so a rebound key shows everywhere at once.

## Emitted after anything changes and has been applied.
signal changed

const FILE: String = "settings.json"

## What the player has chosen.
var data: GameSettings = GameSettings.new()

## The keys each bindable action ships with, taken from the input map before anything is
## rebound, so reset has something to go back to.
var _defaults: Dictionary = {}


func _ready() -> void:
	for action in GameSettings.BINDABLE:
		if InputMap.has_action(action):
			_defaults[action] = InputMap.action_get_events(action).duplicate()
	data = read()
	apply()


## Where the settings are kept.
func path() -> String:
	return SaveService.save_dir.path_join(FILE)


## The settings on disk, or the defaults when there are none or they cannot be read.
func read() -> GameSettings:
	if not FileAccess.file_exists(path()):
		return first_settings()
	var text: String = FileAccess.get_file_as_string(path())
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		Log.warn("Settings", "could not read %s, using defaults" % path())
		return GameSettings.new()
	return GameSettings.from_dictionary(parsed)


## The settings a player starts with before they have chosen any: the defaults, drawn at
## the quality the machine can carry. Ambient occlusion, which High adds, cost three to
## five milliseconds a frame on integrated graphics, measured walking a floor, so a
## machine without a graphics card of its own starts on Medium.
static func first_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new()
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		settings.quality = GameSettings.Quality.MEDIUM
	return settings


## Writes the settings to disk.
func save() -> void:
	DirAccess.make_dir_recursive_absolute(SaveService.save_dir)
	var file: FileAccess = FileAccess.open(path(), FileAccess.WRITE)
	if file == null:
		Log.warn("Settings", "could not write %s" % path())
		return
	file.store_string(JSON.stringify(data.to_dictionary(), "\t"))
	file.close()


## Makes the settings true: the window, the frame rate, the floor, the sound and the keys.
func apply() -> void:
	_apply_window()
	_apply_view()
	_apply_sound()
	_apply_bindings()


## Replaces [param settings] wholesale, applies and saves them.
func change(settings: GameSettings) -> void:
	data = settings
	apply()
	save()
	changed.emit()


## Puts [param action] on [param event] in place of what it had.
func rebind(action: StringName, event: InputEvent) -> void:
	var saved: Dictionary = GameSettings.event_to_data(event)
	if not GameSettings.BINDABLE.has(action) or saved.is_empty():
		return
	data.bindings[action] = [saved]
	apply()
	save()
	changed.emit()


## Puts the kind of item [param id] on belt slot [param index] and keeps it. An empty id
## empties the slot. A kind already on another slot moves, rather than being on two.
func set_belt_slot(index: int, id: StringName) -> void:
	if index < 0 or index >= GameSettings.BELT_SIZE:
		return
	if id != &"":
		for other in GameSettings.BELT_SIZE:
			if data.belt[other] == id:
				data.belt[other] = &""
	data.belt[index] = id
	save()
	changed.emit()


## Remembers that the hint [param id] has been told, so it is never told again (decision 0060).
func note_hint(id: StringName) -> void:
	if not HintBook.ALL.has(id) or data.hints_seen.has(id):
		return
	data.hints_seen.append(id)
	save()
	changed.emit()


## Forgets every hint told, so each is told again when its moment next comes.
func forget_hints() -> void:
	data.hints_seen.clear()
	save()
	changed.emit()


## Puts every action back on the key the game ships with.
func reset_bindings() -> void:
	data.bindings.clear()
	apply()
	save()
	changed.emit()


## The keys [param action] ships with.
func default_events(action: StringName) -> Array:
	return _defaults.get(action, [])


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match data.window_mode:
		GameSettings.WindowMode.FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		GameSettings.WindowMode.BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if data.vsync else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = data.frame_cap


func _apply_view() -> void:
	ProjectSettings.set_setting(WorldView.SETTING, data.view_3d)
	WorldView.quality = data.quality


func _apply_sound() -> void:
	_set_volume("Master", data.master_volume)
	_set_volume("Music", data.music_volume)
	_set_volume("Ambience", data.effects_volume)
	_set_volume("Effects", data.effects_volume)
	_set_volume("UI", data.effects_volume)
	_set_volume("Voice", data.voice_volume if data.voice_enabled else 0.0)
	# The microphone chosen, if this machine still has it; otherwise the system's own.
	var microphones: PackedStringArray = AudioServer.get_input_device_list()
	AudioServer.input_device = data.microphone if microphones.has(data.microphone) else "Default"


## Sets a bus the audio layout has; a bus it does not have yet is left for when it does.
static func _set_volume(bus: String, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index != -1:
		AudioServer.set_bus_volume_db(index, linear_to_db(clampf(linear, 0.0001, 1.0)))


func _apply_bindings() -> void:
	for action in GameSettings.BINDABLE:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		var chosen: Array = data.bindings.get(action, [])
		if chosen.is_empty():
			for event: InputEvent in _defaults.get(action, []):
				InputMap.action_add_event(action, event)
			continue
		for saved: Dictionary in chosen:
			var event: InputEvent = GameSettings.event_from_data(saved)
			if event != null:
				InputMap.action_add_event(action, event)
