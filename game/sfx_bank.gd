class_name SfxBank
extends RefCounted
## Placeholder sound effects, synthesised in code at startup (no audio files):
## filtered noise for swishes and impacts, sine sweeps for thumps and tones.
## Presentation only. Swap for real recordings later by loading files instead.

const MIX_RATE: int = 22050


## Every sound, by name.
static func build() -> Dictionary[StringName, AudioStreamWAV]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1  # Same sounds every run.
	var out: Dictionary[StringName, AudioStreamWAV] = {}

	# Swings: a breathy swish, the heavy one longer and lower.
	out[&"swing_light"] = _wav(_swish(rng, 0.13, 0.10, 0.45), 0.35)
	out[&"swing_heavy"] = _wav(_swish(rng, 0.22, 0.05, 0.30), 0.45)
	# Hits: a noise crack over a falling thump.
	out[&"hit_light"] = _wav(_mix(_noise(rng, 0.07, 0.55, 0.002, 0.018),
			_tone(0.10, 220.0, 90.0, 0.03), 0.9), 0.7)
	out[&"hit_heavy"] = _wav(_mix(_noise(rng, 0.16, 0.35, 0.002, 0.04),
			_tone(0.28, 160.0, 45.0, 0.09), 1.2), 0.9)
	# Block: a short, bright knock.
	out[&"block"] = _wav(_mix(_noise(rng, 0.05, 0.9, 0.001, 0.010),
			_tone(0.08, 900.0, 700.0, 0.02), 0.5), 0.5)
	# Slammed into a wall: a big flat smack.
	out[&"wall_splat"] = _wav(_mix(_noise(rng, 0.3, 0.45, 0.001, 0.06),
			_tone(0.35, 140.0, 50.0, 0.12), 1.1), 0.95)
	# Movement.
	out[&"jump"] = _wav(_tone(0.10, 280.0, 560.0, 0.05), 0.25)
	out[&"land"] = _wav(_mix(_noise(rng, 0.06, 0.15, 0.002, 0.02),
			_tone(0.08, 120.0, 70.0, 0.03), 0.8), 0.4)
	out[&"dash"] = _wav(_swish(rng, 0.16, 0.25, 0.7), 0.35)
	out[&"roll"] = _wav(_noise(rng, 0.25, 0.12, 0.03, 0.08), 0.35)
	# Body hitting the floor.
	out[&"knockdown"] = _wav(_mix(_noise(rng, 0.25, 0.12, 0.003, 0.07),
			_tone(0.30, 110.0, 40.0, 0.10), 1.0), 0.8)
	# Throws: grab is two quick taps.
	var tap: PackedFloat32Array = _noise(rng, 0.03, 0.6, 0.001, 0.008)
	out[&"grab"] = _wav(_concat(tap, _silence(0.04), tap), 0.5)
	# Specials.
	out[&"projectile"] = _wav(_tone(0.22, 1300.0, 380.0, 0.10, true), 0.22)
	out[&"transform"] = _wav(_tremolo(_tone(0.55, 180.0, 1100.0, 0.5), 18.0), 0.35)
	out[&"burst"] = _wav(_mix(_noise(rng, 0.35, 0.5, 0.005, 0.12),
			_tone(0.35, 700.0, 120.0, 0.15), 0.8), 0.7)
	out[&"ko"] = _wav(_tone(0.7, 150.0, 35.0, 0.3), 0.9)
	return out


## A sine (or square) sweeping from f0 to f1 Hz, with a fast attack and an
## exponential decay (time constant `decay` seconds).
static func _tone(dur: float, f0: float, f1: float, decay: float, square: bool = false) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		var f: float = f0 * pow(f1 / f0, t / dur)
		phase += TAU * f / MIX_RATE
		var v: float = sin(phase)
		if square:
			v = 0.6 * signf(v)
		s[i] = v * _env(t, 0.003, decay)
	return s


## Low-passed noise (`bright` 0..1 = filter amount) with an envelope.
static func _noise(rng: RandomNumberGenerator, dur: float, bright: float, attack: float, decay: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var y: float = 0.0
	for i: int in n:
		var t: float = float(i) / MIX_RATE
		y += bright * (rng.randf_range(-1.0, 1.0) - y)
		s[i] = y * _env(t, attack, decay) * (1.0 + 1.5 * (1.0 - bright))
	return s


## Noise whose filter opens and closes (a swish through the air).
static func _swish(rng: RandomNumberGenerator, dur: float, low: float, high: float) -> PackedFloat32Array:
	var n: int = int(dur * MIX_RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var y: float = 0.0
	for i: int in n:
		var k: float = sin(PI * float(i) / n)
		y += lerpf(low, high, k) * (rng.randf_range(-1.0, 1.0) - y)
		s[i] = y * k * k * 2.0
	return s


static func _env(t: float, attack: float, decay: float) -> float:
	return minf(1.0, t / attack) * exp(-t / decay)


static func _tremolo(s: PackedFloat32Array, rate: float) -> PackedFloat32Array:
	for i: int in s.size():
		s[i] *= 0.6 + 0.4 * sin(TAU * rate * float(i) / MIX_RATE)
	return s


## a + b * gain_b, as long as the longer one.
static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gain_b: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(maxi(a.size(), b.size()))
	for i: int in s.size():
		s[i] = (a[i] if i < a.size() else 0.0) + (b[i] * gain_b if i < b.size() else 0.0)
	return s


static func _concat(a: PackedFloat32Array, b: PackedFloat32Array, c: PackedFloat32Array) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.append_array(a)
	s.append_array(b)
	s.append_array(c)
	return s


static func _silence(dur: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(dur * MIX_RATE))
	return s


## 16-bit mono PCM, normalised to `volume` (0..1) of full scale.
static func _wav(s: PackedFloat32Array, volume: float) -> AudioStreamWAV:
	var peak: float = 0.0001
	for v: float in s:
		peak = maxf(peak, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i: int in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i] / peak * volume, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
