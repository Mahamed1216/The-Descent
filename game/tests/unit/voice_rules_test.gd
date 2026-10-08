extends GdUnitTestSuite
## How far a voice carries, and what a voice packet may be (decision 0058): clear through open air
## as far as a line carries, muffled through a wall only from close by, and never a packet the
## game's own encoder would not make.


func test_a_voice_carries_clear_through_open_air_as_far_as_a_line() -> void:
	var open: PackedVector2Array = PackedVector2Array()
	assert_int(VoiceRules.reach(Vector2.ZERO, Vector2(380.0, 0.0), open)).is_equal(VoiceRules.CLEAR)
	assert_int(VoiceRules.reach(Vector2.ZERO, Vector2(390.0, 0.0), open)).is_equal(VoiceRules.NONE)


func test_through_a_wall_or_shut_door_a_voice_is_muffled_and_carries_less() -> void:
	var wall: PackedVector2Array = PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, 200.0)])
	var through: float = ChatRules.RANGE - ChatRules.WALL_PENALTY
	assert_int(VoiceRules.reach(Vector2.ZERO, Vector2(through - 8.0, 0.0), wall)).is_equal(
		VoiceRules.MUFFLED
	)
	assert_int(VoiceRules.reach(Vector2.ZERO, Vector2(through + 8.0, 0.0), wall)).is_equal(
		VoiceRules.NONE
	)


func test_a_voice_reaches_exactly_whom_a_line_reaches() -> void:
	var wall: PackedVector2Array = PackedVector2Array([Vector2(50.0, -200.0), Vector2(50.0, 200.0)])
	for walls: PackedVector2Array in [PackedVector2Array(), wall]:
		for x in range(0, 420, 20):
			var to: Vector2 = Vector2(float(x), 10.0)
			assert_bool(VoiceRules.reach(Vector2.ZERO, to, walls) != VoiceRules.NONE).is_equal(
				ChatRules.carries(Vector2.ZERO, to, walls)
			)


func test_only_one_mono_frame_of_twenty_milliseconds_passes() -> void:
	# Configuration one (SILK, narrow band, 20 ms), mono, one frame; and the CELT full band one.
	assert_bool(VoiceRules.is_voice(_packet(1 << 3, 40))).is_true()
	assert_bool(VoiceRules.is_voice(_packet(31 << 3, 80))).is_true()
	# Stereo; two frames; ten milliseconds; nothing; and too large.
	assert_bool(VoiceRules.is_voice(_packet((1 << 3) | 0x04, 40))).is_false()
	assert_bool(VoiceRules.is_voice(_packet((1 << 3) | 0x01, 40))).is_false()
	assert_bool(VoiceRules.is_voice(_packet(0 << 3, 40))).is_false()
	assert_bool(VoiceRules.is_voice(PackedByteArray())).is_false()
	assert_bool(VoiceRules.is_voice(_packet(1 << 3, VoiceRules.MOST_BYTES + 1))).is_false()


func _packet(toc: int, size: int) -> PackedByteArray:
	var packet: PackedByteArray = PackedByteArray()
	packet.resize(size)
	packet[0] = toc
	return packet
