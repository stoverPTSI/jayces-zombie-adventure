class_name SoundFX
extends Node

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _pool_idx := 0
var _last_dig_ms := 0
var muted := false


func _ready() -> void:
	for i in range(10):
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)
	_build_all_clips()


func toggle_mute() -> bool:
	muted = !muted
	return muted


func play(key: String) -> void:
	if muted or not _streams.has(key):
		return
	if key == "dig" or key == "rock":
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_dig_ms < 95:
			return
		_last_dig_ms = now_ms
	var p := _players[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _players.size()
	p.stream = _streams[key]
	p.pitch_scale = randf_range(0.94, 1.06)
	p.play()


func _build_all_clips() -> void:
	_streams["dig"] = _synth_sweep(150.0, 55.0, 0.09, 0.35, 0.25)
	_streams["rock"] = _synth_sweep(270.0, 75.0, 0.09, 0.4, 0.35)
	_streams["break"] = _synth_sweep(170.0, 46.0, 0.14, 0.45, 0.45)
	_streams["melee"] = _synth_sweep(360.0, 95.0, 0.12, 0.38, 0.20)
	_streams["pistol"] = _synth_noise(0.13, 0.60, 4.5)
	_streams["shotgun"] = _synth_noise(0.24, 0.78, 3.2)
	_streams["rifle"] = _synth_noise(0.09, 0.52, 5.5)
	_streams["hit"] = _synth_sweep(130.0, 62.0, 0.08, 0.32, 0.20)
	_streams["loot"] = _synth_notes([523.25, 659.25, 783.99], 0.065, 0.35)
	_streams["rescue"] = _synth_notes([440.0, 554.37, 659.25, 880.0], 0.085, 0.42)
	_streams["alert"] = _synth_sweep(230.0, 155.0, 0.34, 0.38, 0.15)


func _make_wav(samples: PackedFloat32Array, sample_rate := 22050) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(samples.size() * 2)
	for i in range(samples.size()):
		var v := int(clamp(samples[i], -1.0, 1.0) * 32767.0)
		pcm.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = pcm
	return wav


func _synth_sweep(f0: float, f1: float, dur: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var sr := 22050
	var count := int(dur * sr)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(sr)
		var env := (1.0 - t) * (1.0 - t)
		var tone := sin(phase)
		var n := randf_range(-1.0, 1.0)
		buf[i] = ((tone * (1.0 - noise_mix)) + (n * noise_mix)) * amp * env
	return _make_wav(buf, sr)


func _synth_noise(dur: float, amp: float, decay: float) -> AudioStreamWAV:
	var sr := 22050
	var count := int(dur * sr)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(count)
		var env := exp(-t * decay)
		var raw := randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.45)
		buf[i] = lp * amp * env
	return _make_wav(buf, sr)


func _synth_notes(freqs: Array, step_dur: float, amp: float) -> AudioStreamWAV:
	var sr := 22050
	var total := int((step_dur * freqs.size() + 0.14) * sr)
	var buf := PackedFloat32Array()
	buf.resize(total)
	for n_idx in range(freqs.size()):
		var freq: float = freqs[n_idx]
		var start_i := int(n_idx * step_dur * sr)
		var len_i := int(0.16 * sr)
		for j in range(len_i):
			var idx := start_i + j
			if idx >= total:
				break
			var t := float(j) / float(len_i)
			var env := (1.0 - t) * minf(1.0, t * 18.0)
			buf[idx] += sin(TAU * freq * (float(j) / float(sr))) * amp * env
	return _make_wav(buf, sr)
