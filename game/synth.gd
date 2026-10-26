## Procedural audio for HEXAPULSE. Everything is synthesized at startup, no audio assets.
class_name Synth
extends RefCounted

const RATE := 22050
const BPM := 140.0

static func _to_wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


static func _kick(buf: PackedFloat32Array, start: int, amp: float) -> void:
	var n := buf.size()
	var ph := 0.0
	for j in int(0.30 * RATE):
		var t := float(j) / RATE
		var f := 44.0 + 120.0 * exp(-t * 30.0)
		ph += TAU * f / RATE
		var v := sin(ph) * exp(-t * 8.0) * amp
		if j < 40:
			v += (randf() * 2.0 - 1.0) * 0.25 * amp * (1.0 - j / 40.0)
		buf[(start + j) % n] += v


static func _snare(buf: PackedFloat32Array, start: int, amp: float) -> void:
	var n := buf.size()
	var prev := 0.0
	for j in int(0.22 * RATE):
		var t := float(j) / RATE
		var nz := randf() * 2.0 - 1.0
		var hp := nz - prev * 0.6
		prev = nz
		var v := hp * exp(-t * 16.0) * 0.45 + sin(TAU * 185.0 * t) * exp(-t * 28.0) * 0.35
		buf[(start + j) % n] += v * amp


static func _hat(buf: PackedFloat32Array, start: int, amp: float, decay: float) -> void:
	var n := buf.size()
	var prev := 0.0
	for j in int(0.07 * RATE):
		var t := float(j) / RATE
		var nz := randf() * 2.0 - 1.0
		buf[(start + j) % n] += (nz - prev) * 0.5 * exp(-t * decay) * amp
		prev = nz


static func _bass(buf: PackedFloat32Array, start: int, length: int, f: float, amp: float) -> void:
	var n := buf.size()
	var ph := 0.0
	var lp := 0.0
	for j in length:
		var t := float(j) / RATE
		ph += f / RATE
		var saw := 2.0 * fposmod(ph, 1.0) - 1.0
		var sq := 1.0 if fposmod(ph * 0.5, 1.0) < 0.5 else -1.0
		lp += ((saw * 0.7 + sq * 0.3) - lp) * 0.22
		var env := minf(1.0, t * 300.0) * exp(-t * 5.0) * minf(1.0, float(length - j) / 80.0)
		buf[(start + j) % n] += lp * env * amp


static func _square(buf: PackedFloat32Array, start: int, length: int, f: float, amp: float, decay: float, duty := 0.5) -> void:
	var n := buf.size()
	var ph := 0.0
	for j in length:
		var t := float(j) / RATE
		ph += f / RATE
		var v := 1.0 if fposmod(ph, 1.0) < duty else -1.0
		var env := minf(1.0, t * 400.0) * exp(-t * decay) * minf(1.0, float(length - j) / 60.0)
		buf[(start + j) % n] += v * env * amp


static func _soft_clip(buf: PackedFloat32Array, gain: float) -> void:
	for i in buf.size():
		buf[i] = tanh(buf[i] * gain) * 0.92


## A 4-bar loop at BPM. The visual pulse is synced to its beats.
static func make_music() -> AudioStreamWAV:
	seed(1234)
	var step := 60.0 / BPM / 4.0
	var steps := 64
	var n := int(round(step * steps * RATE))
	var buf := PackedFloat32Array()
	buf.resize(n)
	var roots := [110.0, 87.307, 130.813, 97.999]  # A F C G
	var chords := [[0, 3, 7], [0, 4, 7], [0, 4, 7], [0, 4, 7]]
	var arp := [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 4, 5, 4, 2, 1, 2]
	for s in steps:
		var i0 := int(round(s * step * RATE))
		var bar := int(s / 16.0)
		var root: float = roots[bar]
		var ch: Array = chords[bar]
		if s % 4 == 0:
			_kick(buf, i0, 0.95)
		if s % 8 == 4:
			_snare(buf, i0, 0.8)
		if s % 4 == 2:
			_hat(buf, i0, 0.5, 45.0)
		elif s % 2 == 1:
			_hat(buf, i0, 0.22, 90.0)
		if s % 2 == 0:
			var bf := root * (2.0 if s % 4 == 2 else 1.0) * 0.5
			_bass(buf, i0 + 300, int(step * 2.0 * RATE) - 300, bf, 0.55)
		var k: int = arp[s % 16]
		var semi: int = ch[k % 3] + 12 * int(k / 3.0)
		var lf := root * 4.0 * pow(2.0, semi / 12.0)
		_square(buf, i0, int(step * RATE), lf, 0.075, 12.0, 0.25)
		if s % 16 == 0 or s % 16 == 10:
			_square(buf, i0, int(step * 5.0 * RATE), root * 8.0 * pow(2.0, ch[2] / 12.0), 0.035, 3.0, 0.5)
	_soft_clip(buf, 1.15)
	return _to_wav(buf, true)


static func make_start() -> AudioStreamWAV:
	var n := int(0.45 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for j in n:
		var t := float(j) / RATE
		var f := 180.0 * pow(8.0, t / 0.45)
		ph += f / RATE
		var v := (1.0 if fposmod(ph, 1.0) < 0.5 else -1.0) * 0.22 + sin(TAU * ph * 0.5) * 0.2
		buf[j] = v * minf(1.0, t * 200.0) * (1.0 - t / 0.45)
	return _to_wav(buf)


static func make_death() -> AudioStreamWAV:
	seed(99)
	var n := int(0.9 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	var lp := 0.0
	for j in n:
		var t := float(j) / RATE
		var f := 420.0 * exp(-t * 4.0) + 40.0
		ph += f / RATE
		var sq := 1.0 if fposmod(ph, 1.0) < 0.5 else -1.0
		var nz := randf() * 2.0 - 1.0
		lp += (nz - lp) * (0.5 * exp(-t * 3.0) + 0.05)
		buf[j] = (sq * 0.35 * exp(-t * 3.5) + lp * 0.7 * exp(-t * 5.0)) * minf(1.0, t * 500.0)
	_soft_clip(buf, 1.3)
	return _to_wav(buf)


static func make_chime() -> AudioStreamWAV:
	var n := int(0.6 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_square(buf, 0, int(0.15 * RATE), 880.0, 0.18, 10.0, 0.5)
	_square(buf, int(0.1 * RATE), int(0.5 * RATE), 1318.5, 0.18, 6.0, 0.5)
	_square(buf, int(0.1 * RATE), int(0.5 * RATE), 1760.0, 0.08, 6.0, 0.25)
	return _to_wav(buf)


static func make_tick() -> AudioStreamWAV:
	var n := int(0.08 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_square(buf, 0, n, 660.0, 0.2, 40.0, 0.5)
	_square(buf, 0, n, 990.0, 0.1, 40.0, 0.5)
	return _to_wav(buf)
