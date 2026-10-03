class_name SoundSynth
extends RefCounted
## The few sounds no recording covers, made in code: a fire's crackle and a rift's hum, which
## must loop without a seam for as long as a fire burns, and the hiss of a gas vent. Made the
## same way every time from a fixed seed, as the art is painted; see decision 0033.

const MIX_RATE: int = 44100


## A fire burning: a low roar under pops and crackles, [param seconds] long and looping
## cleanly, since every part of it is noise with no beginning or end.
static func fire_loop(seconds: float = 4.0, seed_value: int = 7) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _rng(seed_value)
	var count: int = int(seconds * MIX_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var low: float = 0.0
	for index in count:
		# Brown noise: white noise leaked through a slow average, the roar of a flame.
		low = low * 0.995 + rng.randf_range(-1.0, 1.0) * 0.05
		samples[index] = low * 0.9
	# Crackles: short bright pops, each dying away in a few milliseconds.
	var pops: int = int(seconds * 14.0)
	for pop in pops:
		var start: int = rng.randi_range(0, count - 1)
		var size: float = rng.randf_range(0.15, 0.6)
		var length: int = rng.randi_range(80, 600)
		for step in length:
			var at: int = (start + step) % count
			var fade: float = exp(-6.0 * float(step) / float(length))
			samples[at] += rng.randf_range(-1.0, 1.0) * size * fade
	return _normalised(samples, 0.7)


## A rift humming: low tones a little apart, beating slowly, over a breath of noise. Every
## tone goes round a whole number of times in [param seconds], so the loop has no seam.
static func rift_hum(seconds: float = 4.0, seed_value: int = 11) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _rng(seed_value)
	var count: int = int(seconds * MIX_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var tones: Array[float] = [55.0, 82.5, 110.25, 165.0]
	var breath: float = 0.0
	for index in count:
		var t: float = float(index) / float(MIX_RATE)
		var swell: float = 0.6 + 0.4 * sin(TAU * t / seconds)
		var value: float = 0.0
		for tone_index in tones.size():
			value += sin(TAU * tones[tone_index] * t) / float(tone_index + 1)
		breath = breath * 0.98 + rng.randf_range(-1.0, 1.0) * 0.02
		samples[index] = value * 0.35 * swell + breath * 0.6
	return _normalised(samples, 0.6)


## A gas vent breathing out: a hiss that swells and dies, [param seconds] long.
static func gas_hiss(seconds: float = 1.2, seed_value: int = 13) -> PackedFloat32Array:
	var rng: RandomNumberGenerator = _rng(seed_value)
	var count: int = int(seconds * MIX_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var last: float = 0.0
	for index in count:
		var white: float = rng.randf_range(-1.0, 1.0)
		# High passed, so it hisses rather than roars.
		var high: float = white - last
		last = white
		var t: float = float(index) / float(count)
		var envelope: float = minf(t * 8.0, 1.0) * pow(1.0 - t, 1.5)
		samples[index] = high * envelope
	return _normalised(samples, 0.6)


## [param samples] as a sixteen-bit wave Godot can play, looping from end to start when
## [param loops].
static func to_stream(samples: PackedFloat32Array, loops: bool) -> AudioStreamWAV:
	var data: PackedByteArray = PackedByteArray()
	data.resize(samples.size() * 2)
	for index in samples.size():
		data.encode_s16(index * 2, int(clampf(samples[index], -1.0, 1.0) * 32767.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	if loops:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## [param samples] scaled so the loudest is [param peak].
static func _normalised(samples: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var loudest: float = 0.0001
	for value in samples:
		loudest = maxf(loudest, absf(value))
	for index in samples.size():
		samples[index] = samples[index] / loudest * peak
	return samples
