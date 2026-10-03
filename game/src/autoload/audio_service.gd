extends Node
## Audio buses, volume, and everything the game plays.
##
## Registered as the [code]AudioService[/code] autoload.
##
## Sound is a gameplay signal in The Descent: heavy armour is loud, a dagger is
## quiet, and other parties are found by what they are heard doing. Routing all
## playback through named buses keeps those categories separable.
##
## Sounds are asked for by cue id from the [SoundBank], never by file. A sound with a
## place in the world plays from that place, so it is heard from where it was made and
## fades with distance; one without a place (the interface, music) plays flat. Music and
## ambience each have two players, crossfaded, so a change of scene never cuts a track
## dead. See decision 0033.

const MASTER_BUS: String = "Master"

## Buses this service expects. Missing buses are reported once, not created,
## because the bus layout belongs in the Godot audio layout resource.
const GAMEPLAY_BUSES: Array[String] = ["Master", "Music", "Ambience", "Effects", "UI"]

## The most sounds playing at once; past it the quietest new ones are dropped, never the
## music or the ambience.
const MAX_VOICES: int = 32

## How long a crossfade takes, in seconds, unless told otherwise.
const FADE: float = 1.6

## How quiet a silent track is, in decibels.
const SILENT_DB: float = -60.0

## The bank everything plays from. Replaceable for tests.
var bank: SoundBank = null

var _last_played: Dictionary = {}
var _voices: Array[Node] = []
var _music: Array[AudioStreamPlayer] = []
var _music_live: int = 0
var _music_cue: StringName = &""
var _ambience: Array[AudioStreamPlayer] = []
var _ambience_live: int = 0
var _ambience_cue: StringName = &""
var _fades: Dictionary = {}


func _ready() -> void:
	for bus_name in GAMEPLAY_BUSES:
		if AudioServer.get_bus_index(bus_name) == -1 and bus_name != MASTER_BUS:
			Log.debug("AudioService", "bus '%s' is not defined yet" % bus_name)
	process_mode = Node.PROCESS_MODE_ALWAYS
	bank = SoundBank.load_default()
	_music = [_track(&"Music"), _track(&"Music")]
	_ambience = [_track(&"Ambience"), _track(&"Ambience")]


## Sets a bus volume from a 0.0 to 1.0 linear value.
func set_bus_volume(bus_name: String, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		Log.warn("AudioService", "unknown bus '%s'" % bus_name)
		return
	AudioServer.set_bus_volume_db(index, linear_to_db(clampf(linear, 0.0, 1.0)))


## Returns a bus volume as a 0.0 to 1.0 linear value.
func get_bus_volume(bus_name: String) -> float:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(index))


## Mutes or unmutes a bus.
func set_bus_muted(bus_name: String, muted: bool) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		Log.warn("AudioService", "unknown bus '%s'" % bus_name)
		return
	AudioServer.set_bus_mute(index, muted)


## Plays cue [param id] flat, wherever the listener is: the interface, a stinger. Returns
## the player, or null when it was not played (unknown, too soon, too many at once).
func play(id: StringName, volume_offset: float = 0.0) -> AudioStreamPlayer:
	var cue: SoundCue = _ready_cue(id)
	if cue == null:
		return null
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = cue.pick(randf())
	player.bus = cue.bus
	player.volume_db = cue.volume_db + volume_offset
	player.pitch_scale = randf_range(cue.pitch_min, cue.pitch_max)
	_start(player, self)
	return player


## Plays cue [param id] from [param at] in the world under [param parent], so it is heard from
## there and fades with distance. Returns the player, or null when it was not played.
func play_at(
	id: StringName, at: Vector2, parent: Node, volume_offset: float = 0.0
) -> AudioStreamPlayer2D:
	if parent == null or not parent.is_inside_tree():
		return null
	var cue: SoundCue = _ready_cue(id)
	if cue == null:
		return null
	var player: AudioStreamPlayer2D = AudioStreamPlayer2D.new()
	player.stream = cue.pick(randf())
	player.bus = cue.bus
	player.volume_db = cue.volume_db + volume_offset
	player.pitch_scale = randf_range(cue.pitch_min, cue.pitch_max)
	player.max_distance = cue.max_distance
	player.attenuation = 1.4
	_start(player, parent)
	player.global_position = at
	return player


## Crossfades the music to cue [param id]; an empty id fades the music out. Asking for what is
## already playing changes nothing.
func play_music(id: StringName, fade: float = FADE) -> void:
	if id == _music_cue:
		return
	_music_cue = id
	_music_live = _crossfade(_music, _music_live, id, fade)


## Crossfades the ambience bed to cue [param id]; an empty id fades it out.
func play_ambience(id: StringName, fade: float = FADE) -> void:
	if id == _ambience_cue:
		return
	_ambience_cue = id
	_ambience_live = _crossfade(_ambience, _ambience_live, id, fade)


## The music playing, or asked for, by cue id.
func get_music() -> StringName:
	return _music_cue


## The ambience playing, or asked for, by cue id.
func get_ambience() -> StringName:
	return _ambience_cue


## How many sounds are playing now, music and ambience aside.
func voice_count() -> int:
	# Iterated untyped: a finished voice is freed, and a typed loop variable errors on a freed
	# object before the validity check can run.
	var alive: Array[Node] = []
	for voice: Variant in _voices:
		if is_instance_valid(voice):
			alive.append(voice as Node)
	_voices = alive
	return _voices.size()


## Forgets when each cue last played, so a test can play the same cue twice at once.
func forget_gaps() -> void:
	_last_played.clear()


## The cue to play, or null when it is unknown, played too recently, or the voices are full.
func _ready_cue(id: StringName) -> SoundCue:
	if bank == null:
		return null
	var cue: SoundCue = bank.cue(id)
	if cue == null or cue.streams.is_empty():
		return null
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(id, -100.0)) < cue.min_gap:
		return null
	if voice_count() >= MAX_VOICES:
		return null
	_last_played[id] = now
	return cue


func _start(player: Node, parent: Node) -> void:
	parent.add_child(player)
	player.finished.connect(player.queue_free)
	_voices.append(player)
	player.call(&"play")


func _track(bus_name: StringName) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.bus = bus_name
	player.volume_db = SILENT_DB
	add_child(player)
	return player


## Fades the live one of [param pair] out and the other in on [param id]; returns which of them
## is live now.
func _crossfade(pair: Array[AudioStreamPlayer], live: int, id: StringName, fade: float) -> int:
	var outgoing: AudioStreamPlayer = pair[live]
	_fade(outgoing, SILENT_DB, fade, true)
	var cue: SoundCue = null if bank == null or id == &"" else bank.cue(id)
	if cue == null or cue.streams.is_empty():
		return live
	var incoming: AudioStreamPlayer = pair[1 - live]
	incoming.stream = cue.pick(randf())
	incoming.volume_db = SILENT_DB
	incoming.pitch_scale = cue.pitch_min
	incoming.play()
	_fade(incoming, cue.volume_db, fade, false)
	return 1 - live


func _fade(player: AudioStreamPlayer, to_db: float, seconds: float, then_stop: bool) -> void:
	if not player.is_inside_tree():
		return
	# One fade per player: a fade out still running must not stop the track faded back in.
	var running: Tween = _fades.get(player.get_instance_id(), null)
	if running != null and running.is_valid():
		running.kill()
	var tween: Tween = create_tween()
	_fades[player.get_instance_id()] = tween
	tween.tween_property(player, "volume_db", to_db, maxf(seconds, 0.01))
	if then_stop:
		tween.tween_callback(player.stop)
