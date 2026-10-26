## Procedural audio for HEXAPULSE. Everything is synthesized at runtime, no audio assets.
## Music is built incrementally (MusicJob.run with a time budget) so the single-threaded
## web build never hitches for long. Each job has its own RNG so it never disturbs gameplay randomness.
class_name Synth
extends RefCounted

const RATE := 22050

# ---------------------------------------------------------------- music styles (one per level)
const MIN := [0, 3, 7]
const MAJ := [0, 4, 7]
const STYLES := {
	"pulse": {"bpm": 140.0, "roots": [110.0, 87.307, 130.813, 97.999], "chords": [MIN, MAJ, MAJ, MAJ],
		"arp": [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 4, 5, 4, 2, 1, 2], "lead": 4.0, "duty": 0.25, "decay": 12.0,
		"kick": "four", "hats": 8, "bass": "eighth", "lead2": false, "seed": 1234},
	"surge": {"bpm": 150.0, "roots": [146.83, 116.54, 98.0, 110.0], "chords": [MIN, MAJ, MIN, MAJ],
		"arp": [0, 2, 1, 2, 0, 2, 1, 3, 0, 2, 1, 2, 4, 3, 2, 1], "lead": 2.0, "duty": 0.5, "decay": 9.0,
		"kick": "four", "hats": 16, "bass": "sixteenth", "lead2": false, "seed": 2201},
	"overdrive": {"bpm": 160.0, "roots": [164.81, 130.81, 146.83, 123.47], "chords": [MIN, MAJ, MAJ, MAJ],
		"arp": [0, 1, 2, 0, 1, 2, 3, 2, 0, 1, 2, 0, 4, 3, 2, 1], "lead": 2.0, "duty": 0.125, "decay": 14.0,
		"kick": "double", "hats": 16, "bass": "off", "lead2": false, "seed": 3307},
	"hyper_pulse": {"bpm": 152.0, "roots": [110.0, 87.307, 130.813, 97.999], "chords": [MIN, MAJ, MAJ, MAJ],
		"arp": [0, 1, 2, 3, 4, 3, 2, 1, 0, 2, 4, 5, 4, 2, 1, 2], "lead": 8.0, "duty": 0.25, "decay": 10.0,
		"kick": "four", "hats": 16, "bass": "sixteenth", "lead2": true, "seed": 4409},
	"hyper_surge": {"bpm": 164.0, "roots": [146.83, 116.54, 98.0, 110.0], "chords": [MIN, MAJ, MIN, MAJ],
		"arp": [0, 2, 1, 2, 0, 2, 1, 3, 0, 2, 1, 2, 4, 3, 2, 1], "lead": 4.0, "duty": 0.125, "decay": 11.0,
		"kick": "double", "hats": 16, "bass": "sixteenth", "lead2": true, "seed": 5503},
	"hyper_overdrive": {"bpm": 174.0, "roots": [164.81, 130.81, 146.83, 123.47], "chords": [MIN, MAJ, MAJ, MAJ],
		"arp": [0, 1, 2, 0, 1, 2, 3, 2, 0, 1, 2, 0, 4, 3, 2, 1], "lead": 4.0, "duty": 0.5, "decay": 13.0,
		"kick": "double", "hats": 16, "bass": "off", "lead2": true, "seed": 6607},
	"singularity": {"bpm": 180.0, "roots": [92.5, 98.0, 92.5, 82.41], "chords": [MIN, MAJ, MIN, MAJ],
		"arp": [0, 3, 1, 4, 2, 5, 1, 3, 0, 4, 2, 5, 3, 1, 4, 2], "lead": 4.0, "duty": 0.5, "decay": 8.0,
		"kick": "broken", "hats": 16, "bass": "sixteenth", "lead2": true, "seed": 7777},
}


class MusicJob extends RefCounted:
	var st: Dictionary
	var rng := RandomNumberGenerator.new()
	var buf := PackedFloat32Array()
	var bytes := PackedByteArray()
	var steps := 128      # 8 bars: A section + varied B section
	var stepi := 0
	var phase := 0        # 0 = notes, 1 = clip+encode, 2 = done
	var idx := 0
	var wav: AudioStreamWAV = null

	func _init(style: Dictionary) -> void:
		st = style
		rng.seed = int(style.seed)
		var step := 60.0 / float(st.bpm) / 4.0
		buf.resize(int(round(step * steps * Synth.RATE)))
		bytes.resize(buf.size() * 2)

	func done() -> bool:
		return phase == 2

	## Works for at most budget_usec microseconds. Returns true when the stream is ready.
	func run(budget_usec: int) -> bool:
		var t_end := Time.get_ticks_usec() + budget_usec
		while phase == 0 and Time.get_ticks_usec() < t_end:
			_note_step(stepi)
			stepi += 1
			if stepi >= steps:
				phase = 1
		while phase == 1 and Time.get_ticks_usec() < t_end:
			var e := mini(idx + 4096, buf.size())
			for i in range(idx, e):
				bytes.encode_s16(i * 2, int(clampf(tanh(buf[i] * 1.15) * 0.92, -1.0, 1.0) * 32000.0))
			idx = e
			if idx >= buf.size():
				wav = AudioStreamWAV.new()
				wav.format = AudioStreamWAV.FORMAT_16_BITS
				wav.mix_rate = Synth.RATE
				wav.data = bytes
				wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
				wav.loop_begin = 0
				wav.loop_end = buf.size()
				phase = 2
		return phase == 2

	func _note_step(s: int) -> void:
		var step := 60.0 / float(st.bpm) / 4.0
		var i0 := int(round(s * step * Synth.RATE))
		var bar := int(s / 16.0) % 4
		var sec := int(s / 64.0)        # 0 = A, 1 = B (reversed arp, lead up an octave on the 2nd half)
		var root: float = st.roots[bar]
		var ch: Array = st.chords[bar]
		var q := s % 16
		match st.kick:
			"four":
				if s % 4 == 0: Synth._kick(buf, i0, 0.95, rng)
			"double":
				if s % 4 == 0 or s % 16 == 14: Synth._kick(buf, i0, 0.95, rng)
			"broken":
				if q in [0, 3, 6, 10, 12]: Synth._kick(buf, i0, 0.95, rng)
		if s % 8 == 4:
			Synth._snare(buf, i0, 0.8, rng)
		if st.kick == "broken" and q == 15:
			Synth._snare(buf, i0, 0.45, rng)
		if s % 4 == 2:
			Synth._hat(buf, i0, 0.5, 45.0, rng)
		elif st.hats == 16 or s % 2 == 1:
			Synth._hat(buf, i0, 0.16 if s % 2 == 0 else 0.22, 90.0, rng)
		match st.bass:
			"eighth":
				if s % 2 == 0:
					Synth._bass(buf, i0 + 300, int(step * 2.0 * Synth.RATE) - 300, root * (2.0 if s % 4 == 2 else 1.0) * 0.5, 0.55)
			"sixteenth":
				Synth._bass(buf, i0 + 200, int(step * Synth.RATE) - 200, root * (1.0 if s % 2 == 1 else 0.5), 0.45)
			"off":
				if s % 4 == 2 or s % 4 == 3:
					Synth._bass(buf, i0 + 200, int(step * Synth.RATE) - 200, root * 0.5, 0.6)
		var k: int = st.arp[q] if sec == 0 else st.arp[15 - q]
		var semi: int = ch[k % 3] + 12 * int(k / 3.0)
		var lf: float = root * float(st.lead) * pow(2.0, semi / 12.0)
		if sec == 1 and s >= 96:
			lf *= 2.0
		Synth._square(buf, i0, int(step * Synth.RATE), lf, 0.075, float(st.decay), float(st.duty))
		if st.lead2 and s % 2 == 0:
			Synth._square(buf, i0, int(step * 2.0 * Synth.RATE), lf * 1.006 * 0.5, 0.04, 6.0, 0.5)
		if q == 0 or q == 10 or (sec == 1 and q == 6):
			Synth._square(buf, i0, int(step * 5.0 * Synth.RATE), root * 8.0 * pow(2.0, ch[2] / 12.0), 0.035, 3.0, 0.5)


static func _to_wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w


static func _kick(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var ph := 0.0
	for j in int(0.30 * RATE):
		var t := float(j) / RATE
		var f := 44.0 + 120.0 * exp(-t * 30.0)
		ph += TAU * f / RATE
		var v := sin(ph) * exp(-t * 8.0) * amp
		if j < 40:
			v += (rng.randf() * 2.0 - 1.0) * 0.25 * amp * (1.0 - j / 40.0)
		buf[(start + j) % n] += v


static func _snare(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var prev := 0.0
	for j in int(0.22 * RATE):
		var t := float(j) / RATE
		var nz := rng.randf() * 2.0 - 1.0
		var hp := nz - prev * 0.6
		prev = nz
		var v := hp * exp(-t * 16.0) * 0.45 + sin(TAU * 185.0 * t) * exp(-t * 28.0) * 0.35
		buf[(start + j) % n] += v * amp


static func _hat(buf: PackedFloat32Array, start: int, amp: float, decay: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var prev := 0.0
	for j in int(0.07 * RATE):
		var t := float(j) / RATE
		var nz := rng.randf() * 2.0 - 1.0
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
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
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
		var nz := rng.randf() * 2.0 - 1.0
		lp += (nz - lp) * (0.5 * exp(-t * 3.0) + 0.05)
		buf[j] = tanh((sq * 0.35 * exp(-t * 3.5) + lp * 0.7 * exp(-t * 5.0)) * minf(1.0, t * 500.0) * 1.3) * 0.92
	return _to_wav(buf)


static func make_chime() -> AudioStreamWAV:
	var n := int(0.6 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_square(buf, 0, int(0.15 * RATE), 880.0, 0.18, 10.0, 0.5)
	_square(buf, int(0.1 * RATE), int(0.5 * RATE), 1318.5, 0.18, 6.0, 0.5)
	_square(buf, int(0.1 * RATE), int(0.5 * RATE), 1760.0, 0.08, 6.0, 0.25)
	return _to_wav(buf)


## Bigger fanfare when a level gets unlocked.
static func make_unlock() -> AudioStreamWAV:
	var n := int(1.0 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var notes := [659.25, 783.99, 987.77, 1318.5]
	for i in notes.size():
		_square(buf, int(i * 0.09 * RATE), int(0.55 * RATE), notes[i], 0.13, 5.0, 0.5)
		_square(buf, int(i * 0.09 * RATE), int(0.55 * RATE), notes[i] * 2.0, 0.04, 7.0, 0.25)
	return _to_wav(buf)


static func make_tick(f := 660.0) -> AudioStreamWAV:
	var n := int(0.08 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_square(buf, 0, n, f, 0.2, 40.0, 0.5)
	_square(buf, 0, n, f * 1.5, 0.1, 40.0, 0.5)
	return _to_wav(buf)


static func make_buzz() -> AudioStreamWAV:
	var n := int(0.18 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	_square(buf, 0, n, 110.0, 0.25, 14.0, 0.5)
	_square(buf, 0, n, 116.5, 0.2, 14.0, 0.5)
	return _to_wav(buf)
