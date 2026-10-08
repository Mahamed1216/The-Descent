class_name VoiceMic
extends Node
## The player's own voice, online (decision 0058). While the voice key is held, what the microphone
## hears is cut into frames of twenty milliseconds, cleaned of noise and squeezed with Opus
## (TwoVoIP), and each frame goes to the instance server, which passes it on to whoever is near
## enough to hear it.
##
## The microphone is opened when the key goes down and closed when it comes up, or when the window
## loses the keys, so it is never listening otherwise. Nothing it hears is kept, here or anywhere.
## Without the TwoVoIP library, as on a platform it was not built for, there is no voice, and the
## game plays on without it.

## A frame of the player's voice, ready to send.
signal frame_ready(frame: int, packet: PackedByteArray)
## The player began speaking aloud, or stopped.
signal toggled(talking: bool)

## What a frame is: forty-eight thousand samples a second, one channel, twenty milliseconds.
const OPUS_RATE: int = 48000
const FRAME_SAMPLES: int = 960
## How hard it squeezes: sixteen thousand bits a second, middling effort, tuned for speech.
const BITRATE: int = 16000
const COMPLEXITY: int = 5

## Where the sound comes from: the microphone, or for a test a callable answering that many frames
## of sound, as the microphone would, at [member input_rate].
var source: Callable = Callable()
## How many samples a second [member source] gives; the microphone's own rate unless set.
var input_rate: int = 0
## Whether the player is speaking aloud now.
var talking: bool = false

var _encoder: Object = null
## The rate the encoder was made for: made again if the microphone's changes.
var _encoder_rate: int = 0
var _frame: int = 0


## Whether this machine can speak aloud at all: whether the TwoVoIP library is here.
static func is_available() -> bool:
	return ClassDB.class_exists(&"TwovoipOpusEncoder")


## Makes the encoder before anybody speaks: made at the first word, its making would hold that
## word back, and what was heard meanwhile would go out all at once.
func _ready() -> void:
	if is_available():
		_ready_encoder()


## Opens the microphone and begins sending. Whether it could.
func start() -> bool:
	if talking:
		return true
	if not _ready_encoder():
		return false
	if source.is_null() and AudioServer.set_input_device_active(true) != OK:
		return false
	_encoder.call(&"reset_opus_encoder")
	_frame = 0
	talking = true
	toggled.emit(true)
	return true


## Stops sending, and closes the microphone.
func stop() -> void:
	if not talking:
		return
	talking = false
	if source.is_null():
		AudioServer.set_input_device_active(false)
	toggled.emit(false)


func _notification(what: int) -> void:
	# Keys let go of while the window was elsewhere never arrive: the microphone closes regardless.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		stop()


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	if not talking:
		return
	var needed: int = int(_encoder.call(&"get_required_input_chunk_size"))
	# Everything heard since the last frame, a frame at a time.
	for _guard in 50:
		var chunk: PackedVector2Array = _read(needed)
		if chunk.size() < needed or int(_encoder.call(&"process_chunk", chunk)) < 0:
			return
		var packet: PackedByteArray = _encoder.call(&"encode_chunk", PackedByteArray())
		if not packet.is_empty():
			frame_ready.emit(_frame, packet)
			_frame = (_frame + 1) % VoiceRules.FRAME_WRAP


func _read(needed: int) -> PackedVector2Array:
	if not source.is_null():
		return source.call(needed)
	if AudioServer.get_input_frames_available() < needed:
		return PackedVector2Array()
	return AudioServer.get_input_frames(needed)


## Makes the encoder, for the rate sound comes at now. Whether there is one.
func _ready_encoder() -> bool:
	if not is_available():
		return false
	var rate: int = input_rate if input_rate > 0 else int(AudioServer.get_input_mix_rate())
	if _encoder != null and rate == _encoder_rate:
		return true
	var encoder: Object = ClassDB.instantiate(&"TwovoipOpusEncoder")
	var denoiser: int = ClassDB.class_get_integer_constant(
		&"TwovoipOpusEncoder", &"DENOISER_RNNOISE"
	)
	var no_gain: int = ClassDB.class_get_integer_constant(&"TwovoipOpusEncoder", &"AGC_DISABLED")
	if encoder.call(&"initialize", rate, OPUS_RATE, 1, denoiser, no_gain, FRAME_SAMPLES) != OK:
		Log.warn("Voice", "the voice encoder would not start at %d samples a second" % rate)
		return false
	if not encoder.call(&"create_opus_encoder", BITRATE, COMPLEXITY, true):
		Log.warn("Voice", "the Opus encoder would not start")
		return false
	_encoder = encoder
	_encoder_rate = rate
	return true
