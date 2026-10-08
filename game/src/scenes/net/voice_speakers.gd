class_name VoiceSpeakers
extends Node
## The voices the instance server passes on, played (decision 0058).
##
## Each voice is a stream of its own, decoded from Opus (TwoVoIP) and held back an eighth of a
## second, so frames that come a little late still play in turn, and one lost is covered from the
## next. A voice the player sees comes from the speaker: louder near, quieter far. One they do not
## see comes from nowhere in particular, at one loudness, and through a muffle when a wall or shut
## door stands between. A voice that pauses is let run out; one silent a few seconds is let go.
## The settings' TALK tab turns voices off, and sets how loud they are.

## How much of a voice is held back before it plays, in seconds.
const HELD_BACK_SECONDS: float = 0.12
## How long a voice silent is let go, in seconds.
const IDLE_SECONDS: float = 4.0
## How loud a voice is: a seen speaker near and at the edge of hearing, and an unseen one, clear
## and muffled, in decibels.
const NEAR_DB: float = 0.0
const FAR_DB: float = -14.0
const UNSEEN_DB: float = -6.0
const MUFFLED_DB: float = -10.0
## The buses voices play on: plain, and muffled.
const BUS: StringName = &"Voice"
const MUFFLED_BUS: StringName = &"VoiceMuffled"


## One voice being played.
class Voice:
	extends RefCounted

	var player: AudioStreamPlayer = null
	var playback: Object = null
	var how: int = VoiceRules.CLEAR
	var last_frame: int = -1
	var heard_at: float = -INF
	## Whether it waits, silent, for enough to be held back before it plays.
	var waiting: bool = true


## Where the other players shown are kept, to find a speaker the player sees.
var things: SeenThings = null
## The player's own delver, to judge how far a speaker stands.
var listener: Node2D = null

## Every voice being played, by the stream the server gives it.
var _voices: Dictionary = {}


## Whether this machine can play voices at all: whether the TwoVoIP library is here.
static func is_available() -> bool:
	return ClassDB.class_exists(&"AudioStreamOpus")


## The ids of the players the player sees who are speaking now.
func speaking() -> Array[int]:
	var ids: Array[int] = []
	var now: float = _now()
	for stream: int in _voices.keys():
		var voice: Voice = _voices[stream]
		if voice.how == VoiceRules.SEEN and now - voice.heard_at < VoiceRules.PAUSE_SECONDS:
			ids.append(stream)
	return ids


## Plays frame [param frame] of the voice the server passes on as [param stream].
func hear(stream: int, how: int, frame: int, packet: PackedByteArray) -> void:
	if not Settings.data.voice_enabled or not is_available():
		return
	var now: float = _now()
	var voice: Voice = _voices.get(stream, null)
	if voice == null:
		voice = _open()
		_voices[stream] = voice
	var fresh: bool = now - voice.heard_at > VoiceRules.PAUSE_SECONDS or frame < voice.last_frame
	if fresh and not voice.waiting:
		voice.playback.call(&"mark_end_opus_stream", false)
		voice.waiting = true
	elif not fresh and frame == voice.last_frame + 2:
		# One frame lost on the way: what the next carries of it covers the gap.
		voice.playback.call(&"push_opus_packet", packet, 0, 1)
	voice.playback.call(&"push_opus_packet", packet, 0, 0)
	voice.last_frame = frame
	voice.heard_at = now
	voice.how = how
	voice.player.bus = MUFFLED_BUS if how == VoiceRules.MUFFLED else BUS
	var held: float = float(voice.playback.call(&"queue_length_frames")) / VoiceMic.OPUS_RATE
	if voice.waiting and held >= HELD_BACK_SECONDS:
		voice.playback.call(&"mark_end_opus_stream", true)
		voice.waiting = false


## Stops every voice, as when voices are turned off or the floor is left.
func clear() -> void:
	for voice: Voice in _voices.values():
		voice.player.queue_free()
	_voices.clear()


func _process(_delta: float) -> void:
	var now: float = _now()
	for stream: int in _voices.keys():
		var voice: Voice = _voices[stream]
		if now - voice.heard_at > IDLE_SECONDS:
			voice.player.queue_free()
			_voices.erase(stream)
			continue
		if not voice.waiting and now - voice.heard_at > VoiceRules.PAUSE_SECONDS:
			# It paused: what is held back runs out, and it waits for more.
			voice.playback.call(&"mark_end_opus_stream", false)
			voice.waiting = true
		voice.player.volume_db = _loudness(stream, voice.how)


## How loud the voice [param stream] is heard [param how] plays now.
func _loudness(stream: int, how: int) -> float:
	if how == VoiceRules.MUFFLED:
		return MUFFLED_DB
	if how != VoiceRules.SEEN or things == null or listener == null:
		return UNSEEN_DB
	var speaker: Node2D = things.get_thing(stream)
	if speaker == null:
		return UNSEEN_DB
	var apart: float = speaker.global_position.distance_to(listener.global_position)
	return lerpf(NEAR_DB, FAR_DB, clampf(apart / ChatRules.RANGE, 0.0, 1.0))


func _open() -> Voice:
	var voice: Voice = Voice.new()
	var stream: AudioStream = ClassDB.instantiate(&"AudioStreamOpus")
	stream.set(&"opus_sample_rate", VoiceMic.OPUS_RATE)
	stream.set(&"opus_channels", 1)
	voice.player = AudioStreamPlayer.new()
	voice.player.stream = stream
	voice.player.bus = BUS
	add_child(voice.player)
	voice.player.play()
	voice.playback = voice.player.get_stream_playback()
	return voice


static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
