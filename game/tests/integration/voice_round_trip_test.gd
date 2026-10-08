extends GdUnitTestSuite
## A voice through TwoVoIP and back (decision 0058): what the game's own encoder makes of a voice is
## what the server passes on, and what a player's machine plays. A tone stands in for a microphone,
## at the rate a microphone gives it.

var _voices_before: bool = true


func before_test() -> void:
	_voices_before = Settings.data.voice_enabled
	Settings.data.voice_enabled = true


func after_test() -> void:
	Settings.data.voice_enabled = _voices_before


func test_the_library_is_here() -> void:
	assert_bool(VoiceMic.is_available()).is_true()
	assert_bool(VoiceSpeakers.is_available()).is_true()


func test_every_frame_the_encoder_makes_is_one_the_server_passes_on() -> void:
	var frames: Array = await _speak(0.5)
	assert_int(frames.size()).is_greater_equal(20)
	for frame: Array in frames:
		assert_bool(VoiceRules.is_voice(frame[1])).is_true()
	# Numbered from nought, in order.
	for index in frames.size():
		assert_int(int(frames[index][0])).is_equal(index)


func test_what_was_said_is_played_and_heard_from_the_speaker() -> void:
	var frames: Array = await _speak(0.4)
	var speakers: VoiceSpeakers = auto_free(VoiceSpeakers.new())
	add_child(speakers)
	for frame: Array in frames:
		speakers.hear(7, VoiceRules.SEEN, int(frame[0]), frame[1])
	var voice: Object = speakers._voices[7]
	var playback: Object = voice.playback
	# Every frame decoded into twenty milliseconds of sound, of which none has played yet here:
	# nothing plays it with no sound card.
	assert_int(int(playback.call(&"queue_length_frames"))).is_greater_equal(
		VoiceMic.FRAME_SAMPLES * frames.size() / 2
	)
	# Held back an eighth of a second, it began.
	assert_bool(voice.waiting).is_false()
	assert_array(speakers.speaking()).contains_exactly([7])


func test_a_muffled_voice_plays_through_the_muffle_and_from_nowhere() -> void:
	var frames: Array = await _speak(0.2)
	var speakers: VoiceSpeakers = auto_free(VoiceSpeakers.new())
	add_child(speakers)
	for frame: Array in frames:
		speakers.hear(-3, VoiceRules.MUFFLED, int(frame[0]), frame[1])
	var voice: Object = speakers._voices[-3]
	assert_str(String(voice.player.bus)).is_equal(String(VoiceSpeakers.MUFFLED_BUS))
	# Nobody seen is speaking.
	assert_array(speakers.speaking()).is_empty()


func test_voices_turned_off_play_nothing() -> void:
	var frames: Array = await _speak(0.2)
	var speakers: VoiceSpeakers = auto_free(VoiceSpeakers.new())
	add_child(speakers)
	Settings.data.voice_enabled = false
	for frame: Array in frames:
		speakers.hear(7, VoiceRules.SEEN, int(frame[0]), frame[1])
	assert_dict(speakers._voices).is_empty()


## What the encoder makes of [param seconds] of a tone, as [frame, packet] pairs.
func _speak(seconds: float) -> Array:
	var mic: VoiceMic = auto_free(VoiceMic.new())
	mic.input_rate = VoiceMic.OPUS_RATE
	var tone: Dictionary = {"began": Time.get_ticks_usec(), "given": 0}
	mic.source = func(needed: int) -> PackedVector2Array:
		var owed: int = int(float(Time.get_ticks_usec() - int(tone["began"])) * 0.048)
		if owed - int(tone["given"]) < needed:
			return PackedVector2Array()
		var chunk: PackedVector2Array = PackedVector2Array()
		chunk.resize(needed)
		for index in needed:
			var at: float = float(int(tone["given"]) + index) / 48000.0
			chunk[index] = Vector2.ONE * 0.3 * sin(TAU * 220.0 * at)
		tone["given"] = int(tone["given"]) + needed
		return chunk
	var frames: Array = []
	mic.frame_ready.connect(
		func(frame: int, packet: PackedByteArray) -> void: frames.append([frame, packet])
	)
	add_child(mic)
	assert_bool(mic.start()).is_true()
	# Waited out on the clock on the wall, as the tone is given: a timer here may run faster.
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	mic.stop()
	return frames
