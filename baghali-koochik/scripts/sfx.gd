class_name Sfx
extends RefCounted
## صداهای بازی با ریاضیات ساخته می‌شوند (بدون فایل صوتی) و کش می‌شوند.

const RATE := 44100

static var _cache: Dictionary = {}


static func get_sound(id: String) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var s: AudioStreamWAV
	match id:
		"coin":
			s = _coin()
		"levelup":
			s = _levelup()
		_:
			s = _click()
	_cache[id] = s
	return s


## صدای سکه: دو نت صعودی کوتاه
static func _coin() -> AudioStreamWAV:
	var dur := 0.28
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := 880.0 if t < 0.1 else 1320.0
		phase += TAU * f / RATE
		var env := exp(-t * 8.0) * minf(t / 0.004, 1.0)
		samples[i] = (sin(phase) * 0.7 + sin(phase * 2.0) * 0.3) * env * 0.7
	return _stream(samples)


## صدای کلیک کوتاه
static func _click() -> AudioStreamWAV:
	var dur := 0.07
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		phase += TAU * 950.0 / RATE
		var env := exp(-t * 45.0) * minf(t / 0.002, 1.0)
		samples[i] = sin(phase) * env * 0.5
	return _stream(samples)


## آهنگ ارتقا: آرپژ صعودی
static func _levelup() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var note_len := 0.14
	var dur := note_len * float(notes.size()) + 0.35
	var n := int(RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var ni := mini(int(t / note_len), notes.size() - 1)
		var nt := t - float(ni) * note_len
		phase += TAU * float(notes[ni]) / RATE
		var env := exp(-nt * 6.0) * minf(nt / 0.004, 1.0)
		samples[i] = (sin(phase) + 0.35 * sin(phase * 2.0)) * env * 0.6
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
