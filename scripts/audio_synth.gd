extends Node

const SR: int = 44100

var engine_low: AudioStreamPlayer
var engine_high: AudioStreamPlayer
var ers_player: AudioStreamPlayer
var wind_player: AudioStreamPlayer
var tyre_player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer

var beep_wav: AudioStreamWAV
var go_wav: AudioStreamWAV
var shift_wav: AudioStreamWAV
var crackle_wav: AudioStreamWAV
var crash_wav: AudioStreamWAV
var click_wav: AudioStreamWAV
var whoosh_wav: AudioStreamWAV
var cheer_wav: AudioStreamWAV

var sound_enabled: bool = true
var eng_pitch: float = 0.7
var shift_dip: float = 0.0
var whoosh_cd: float = 0.0

func _ready() -> void:
	engine_low = _make_loop(_build_engine_wav(105.0, false))
	engine_high = _make_loop(_build_engine_wav(210.0, true))
	ers_player = _make_loop(_build_tone_loop(520.0, 0.35))
	wind_player = _make_loop(_build_noise_loop(0.16, 0.14))
	tyre_player = _make_loop(_build_tone_loop(860.0, 0.42))

	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)

	beep_wav = _build_tone_burst(440.0, 0.13, 0.40)
	go_wav = _build_chord_burst([660.0, 880.0, 1320.0], 0.32, 0.45)
	shift_wav = _build_noise_burst(0.065, 0.48, 180.0)
	crackle_wav = _build_crackle_burst(0.20, 0.32)
	crash_wav = _build_noise_burst(0.24, 0.68, 95.0)
	click_wav = _build_tone_burst(920.0, 0.04, 0.28)
	whoosh_wav = _build_noise_burst(0.22, 0.34, 340.0)
	cheer_wav = _build_chord_burst([523.25, 659.25, 783.99, 1046.5], 0.65, 0.38)

func set_sound_enabled(on: bool) -> void:
	sound_enabled = on
	AudioServer.set_bus_mute(0, not on)

func update_telemetry(rpm01: float, speed01: float, slip01: float, racing: bool, ers_on: bool, on_kerb: bool, dt: float) -> void:
	if whoosh_cd > 0.0:
		whoosh_cd -= dt
	shift_dip = move_toward(shift_dip, 0.0, dt * 8.0)

	var target_p: float = lerpf(0.68, 2.38, rpm01) if racing else lerpf(0.55, 1.30, rpm01)
	target_p -= shift_dip * 0.22
	eng_pitch = lerpf(eng_pitch, target_p, 1.0 - exp(-18.0 * dt))

	var base_lin: float = (0.28 + rpm01 * 0.22) if racing else 0.07
	engine_low.pitch_scale = maxf(0.2, eng_pitch)
	engine_low.volume_db = linear_to_db(maxf(0.0005, base_lin * (1.0 - shift_dip * 0.35)))

	engine_high.pitch_scale = maxf(0.2, eng_pitch * 1.12)
	engine_high.volume_db = linear_to_db(maxf(0.0005, base_lin * smoothstep(0.38, 0.96, rpm01) * 0.65))

	var ers_v: float = 0.24 if (racing and ers_on) else 0.0001
	ers_player.pitch_scale = lerpf(0.85, 1.85, speed01)
	ers_player.volume_db = linear_to_db(ers_v)

	var wind_v: float = pow(speed01, 1.6) * 0.24 if racing else 0.0001
	wind_player.pitch_scale = 0.75 + speed01 * 0.9
	wind_player.volume_db = linear_to_db(maxf(0.0001, wind_v))

	var tyre_v: float = clampf(slip01 * 0.9 + (0.35 if on_kerb else 0.0), 0.0, 1.0) * 0.22 if racing else 0.0001
	tyre_player.pitch_scale = 0.38 if on_kerb else lerpf(0.85, 1.35, slip01)
	tyre_player.volume_db = linear_to_db(maxf(0.0001, tyre_v))

func on_upshift() -> void:
	shift_dip = 1.0
	_play_sfx(shift_wav, 0.0)

func on_downshift() -> void:
	_play_sfx(crackle_wav, -2.0)

func play_beep(is_go: bool) -> void:
	_play_sfx(go_wav if is_go else beep_wav, 0.0)

func play_click() -> void:
	_play_sfx(click_wav, -4.0)

func play_crash() -> void:
	_play_sfx(crash_wav, 1.5)

func play_cheer() -> void:
	_play_sfx(cheer_wav, 0.0)

func play_whoosh() -> void:
	if whoosh_cd > 0.0:
		return
	whoosh_cd = 0.45
	_play_sfx(whoosh_wav, -1.0)

func _play_sfx(wav: AudioStreamWAV, db: float) -> void:
	if not sound_enabled or wav == null:
		return
	sfx_player.stream = wav
	sfx_player.volume_db = db
	sfx_player.play()

func _make_loop(wav: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p

static func _floats_to_wav(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var n: int = samples.size()
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in range(n):
		var s: int = clampi(int(round(samples[i] * 32767.0)), -32768, 32767)
		if s < 0:
			s += 65536
		bytes[i * 2] = s & 0xFF
		bytes[i * 2 + 1] = (s >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav

static func _build_engine_wav(freq: float, upper: bool) -> AudioStreamWAV:
	var cycles: int = 48 if upper else 24
	var count: int = int(round(float(cycles) * (float(SR) / freq)))
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t: float = (float(i) / float(count)) * float(cycles) * TAU
		var v: float = (sin(t) * 0.42 + sin(t * 2.0) * 0.30 + sin(t * 3.0) * 0.18 + sin(t * 5.0) * 0.10) if upper \
			else (sin(t) * 0.50 + sin(t * 1.5) * 0.25 + sin(t * 2.0) * 0.18 + sin(t * 4.0) * 0.09)
		buf[i] = tanh(v * 1.35) * 0.55
	return _floats_to_wav(buf, true)

static func _build_tone_loop(freq: float, amp: float) -> AudioStreamWAV:
	var cycles: int = 32
	var count: int = int(round(float(cycles) * (float(SR) / freq)))
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var t: float = (float(i) / float(count)) * float(cycles) * TAU
		buf[i] = (sin(t) * 0.65 + sin(t * 2.0) * 0.35) * amp
	return _floats_to_wav(buf, true)

static func _build_noise_loop(lp: float, amp: float) -> AudioStreamWAV:
	var count: int = SR
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var prev: float = 0.0
	for i in range(count):
		prev = lerpf(prev, rng.randf_range(-1.0, 1.0), lp)
		buf[i] = prev * amp
	return _floats_to_wav(buf, true)

static func _build_tone_burst(freq: float, dur: float, amp: float) -> AudioStreamWAV:
	var count: int = int(round(float(SR) * dur))
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var u: float = float(i) / float(count)
		var env: float = sin(minf(1.0, u * 10.0) * PI * 0.5) * (1.0 - u)
		var t: float = (float(i) / float(SR)) * freq * TAU
		buf[i] = (sin(t) * 0.8 + sin(t * 2.0) * 0.2) * env * amp
	return _floats_to_wav(buf, false)

static func _build_chord_burst(freqs: Array, dur: float, amp: float) -> AudioStreamWAV:
	var count: int = int(round(float(SR) * dur))
	var buf := PackedFloat32Array()
	buf.resize(count)
	for i in range(count):
		var u: float = float(i) / float(count)
		var env: float = minf(1.0, u * 16.0) * pow(1.0 - u, 1.4)
		var s: float = 0.0
		for f in freqs:
			s += sin((float(i) / float(SR)) * float(f) * TAU)
		buf[i] = (s / float(freqs.size())) * env * amp
	return _floats_to_wav(buf, false)

static func _build_noise_burst(dur: float, amp: float, thump_freq: float) -> AudioStreamWAV:
	var count: int = int(round(float(SR) * dur))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(count):
		var u: float = float(i) / float(count)
		var env: float = pow(1.0 - u, 2.2)
		var white: float = rng.randf_range(-1.0, 1.0)
		var thump: float = sin((float(i) / float(SR)) * thump_freq * (1.0 - u * 0.5) * TAU)
		buf[i] = (white * 0.55 + thump * 0.45) * env * amp
	return _floats_to_wav(buf, false)

static func _build_crackle_burst(dur: float, amp: float) -> AudioStreamWAV:
	var count: int = int(round(float(SR) * dur))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(count):
		var u: float = float(i) / float(count)
		var pop: float = 1.0 if sin(u * 45.0) > 0.72 else 0.12
		buf[i] = rng.randf_range(-1.0, 1.0) * pop * (1.0 - u) * amp
	return _floats_to_wav(buf, false)
