extends RefCounted
class_name GameTones

static func make_tone(frequency: float, duration: float, end_frequency: float = -1.0) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var count := int(duration * sound.mix_rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / maxf(count - 1, 1)
		var hz := lerpf(frequency, end_frequency if end_frequency > 0 else frequency, t)
		phase += TAU * hz / sound.mix_rate
		var envelope := minf(t * 20, 1.0) * pow(1.0 - t, 2)
		data.encode_s16(i * 2, int(sin(phase) * envelope * 5000))
	sound.data = data
	return sound
