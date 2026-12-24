class_name Sfx
extends RefCounted
## صداهای بازی با ریاضیات ساخته می‌شوند (تولید PCM) — بدون هیچ فایل صوتی.
## خروجی: AudioStreamWAV خام ۱۶ بیتی.

const RATE := 44100


## صدای برداشتن کریستال: پرش اکتاو به‌سمت بالا با افول نمایی
static func pickup() -> AudioStreamWAV:
	var dur := 0.24
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var f := 660.0 * pow(2.0, k)
		phase += TAU * f / RATE
		var env := exp(-t * 9.0) * minf(t / 0.004, 1.0)
		samples[i] = (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * 0.8
	return _stream(samples)


## صدای پرش: جهش کوتاه کم‌به‌بالا
static func jump() -> AudioStreamWAV:
	var dur := 0.16
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / dur
		var f := 270.0 * pow(2.0, k * 0.9)
		phase += TAU * f / RATE
		var env := exp(-t * 8.0) * minf(t / 0.003, 1.0)
		samples[i] = sin(phase) * env * 0.55
	return _stream(samples)


## آهنگ پیروزی: آرپژ صعودی
static func win() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5, 1318.5]
	var note_len := 0.15
	var tail := 0.6
	var dur := note_len * float(notes.size()) + tail
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var ni := mini(int(t / note_len), notes.size() - 1)
		var nt := t - float(ni) * note_len
		var f: float = notes[ni]
		phase += TAU * f / RATE
		var env := exp(-nt * 5.5) * minf(nt / 0.004, 1.0)
		samples[i] = (sin(phase) + 0.35 * sin(phase * 2.0)) * env * 0.55
	return _stream(samples)


static func _stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav
