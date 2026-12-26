class_name SfxSynthesizer
extends Node

## Zero-asset procedural 16-bit PCM AudioStreamWAV synthesizer listening to
## EventBus.sfx_requested. Automatically stays silent in --headless mode.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 12

var _is_headless: bool = false
var _is_muted: bool = false
var _clips: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _bgm_player: AudioStreamPlayer = null
var _bgm_clip: AudioStreamWAV = null
var _pool_cursor: int = 0
var _connected_bus: Node = null


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_build_all_clips()
	if not _is_headless:
		_build_player_pool()
		_start_ambient_bgm()
	_connect_event_bus()


func _exit_tree() -> void:
	if _connected_bus != null and is_instance_valid(_connected_bus):
		var cb: Callable = Callable(self, &"_on_sfx_requested")
		if _connected_bus.has_signal(&"sfx_requested") and _connected_bus.is_connected(&"sfx_requested", cb):
			_connected_bus.disconnect(&"sfx_requested", cb)
		var mute_cb: Callable = Callable(self, &"_on_audio_mute_toggled")
		if _connected_bus.has_signal(&"audio_mute_toggled") and _connected_bus.is_connected(&"audio_mute_toggled", mute_cb):
			_connected_bus.disconnect(&"audio_mute_toggled", mute_cb)
	_connected_bus = null


func _notification(what: int) -> void:
	if _bgm_player == null or not is_instance_valid(_bgm_player):
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_bgm_player.stream_paused = true
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_bgm_player.stream_paused = _is_muted


func set_muted(muted: bool) -> void:
	_is_muted = muted
	if _is_muted:
		for player: AudioStreamPlayer in _players:
			if is_instance_valid(player) and player.playing:
				player.stop()
	if _bgm_player != null and is_instance_valid(_bgm_player):
		_bgm_player.volume_db = -80.0 if _is_muted else -17.5
		_bgm_player.stream_paused = _is_muted


func is_muted() -> bool:
	return _is_muted


func play_sfx(sfx_name: String) -> void:
	if _is_headless or _is_muted or _players.is_empty():
		return
	var canonical: String = _resolve_alias(sfx_name)
	var clip: AudioStreamWAV = get_clip(canonical)
	if clip == null:
		return
	var player: AudioStreamPlayer = _players[_pool_cursor]
	_pool_cursor = (_pool_cursor + 1) % _players.size()
	player.stream = clip
	if canonical == "shoot" or canonical == "hit" or canonical == "bite" or canonical == "armor_hit":
		player.pitch_scale = randf_range(0.94, 1.07)
	else:
		player.pitch_scale = 1.0
	player.volume_db = _volume_for_clip(canonical)
	player.play()


func get_clip(sfx_name: String) -> AudioStreamWAV:
	var canonical: String = _resolve_alias(sfx_name)
	if _clips.is_empty():
		_build_all_clips()
	var raw: Variant = _clips.get(canonical, null)
	if raw is AudioStreamWAV:
		return raw as AudioStreamWAV
	return null


func get_available_clip_names() -> PackedStringArray:
	if _clips.is_empty():
		_build_all_clips()
	var names: PackedStringArray = PackedStringArray()
	for key: Variant in _clips.keys():
		if key is String:
			names.append(key as String)
	return names


func _on_sfx_requested(sfx_name: String) -> void:
	play_sfx(sfx_name)


func _on_audio_mute_toggled(muted: bool) -> void:
	set_muted(muted)


func _connect_event_bus() -> void:
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	if bus.has_signal(&"sfx_requested"):
		var cb: Callable = Callable(self, &"_on_sfx_requested")
		if not bus.is_connected(&"sfx_requested", cb):
			bus.connect(&"sfx_requested", cb)
	if bus.has_signal(&"audio_mute_toggled"):
		var mute_cb: Callable = Callable(self, &"_on_audio_mute_toggled")
		if not bus.is_connected(&"audio_mute_toggled", mute_cb):
			bus.connect(&"audio_mute_toggled", mute_cb)
	_connected_bus = bus


func _start_ambient_bgm() -> void:
	if _is_headless:
		return
	_bgm_clip = _synth_daytime_groove_loop()
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.name = "BgmPlayer"
	_bgm_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_player.bus = &"Master"
	_bgm_player.volume_db = -80.0 if _is_muted else -17.5
	_bgm_player.stream = _bgm_clip
	add_child(_bgm_player)
	_bgm_player.play()
	_bgm_player.stream_paused = _is_muted


func _build_player_pool() -> void:
	for i: int in range(POOL_SIZE):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		player.bus = &"Master"
		add_child(player)
		_players.append(player)


func _resolve_alias(raw_name: String) -> String:
	var k: String = raw_name.strip_edges().to_lower()
	match k:
		"place", "plant_place", "plant":
			return "plant"
		"fuse", "plant_fused", "fusion":
			return "fusion"
		"pea_shoot", "fire", "shoot":
			return "shoot"
		"splat", "pea_hit", "impact", "hit":
			return "hit"
		"bucket_hit", "metal_hit", "armor_hit", "clang":
			return "armor_hit"
		"cone_hit", "plastic_hit":
			return "cone_hit"
		"chomp", "eat", "zombie_bite", "bite":
			return "bite"
		"sun_collect", "sun_pop", "sun":
			return "sun"
		"cherry_bomb", "potato_mine", "boom", "explode", "explosion":
			return "explosion"
		"sun_bomb", "solar_boom":
			return "sun_bomb"
		"dig", "remove", "shovel":
			return "shovel"
		"lawn_mower", "mower":
			return "mower"
		"jump", "pole_vault", "vault":
			return "vault"
		"huge_wave", "final_wave", "siren", "wave":
			return "wave"
		"win", "level_completed", "victory":
			return "victory"
		"lose", "level_failed", "defeat":
			return "defeat"
		"select", "button", "click", "ui_click":
			return "ui_click"
		"reject", "buzzer", "invalid", "error":
			return "error"
		"mine_arm", "armed", "arm":
			return "arm"
		"cherry_heal", "heal":
			return "heal"
		"plant_food", "pf_activate", "super":
			return "plant_food"
		"plant_food_drop", "plant_food_collect", "pf_collect":
			return "plant_food_drop"
		"gatling", "gatling_pea", "barrage":
			return "gatling_pea"
		"iron_armor", "armor_up":
			return "iron_armor"
		"ready_set", "ready_set_plant", "intro_slam":
			return "ready_set"
		"plant_go", "intro_plant":
			return "plant_go"
		_:
			return "ui_click"


func _volume_for_clip(canonical: String) -> float:
	match canonical:
		"explosion", "sun_bomb":
			return -4.0
		"fusion", "victory", "wave":
			return -5.0
		"shoot", "hit", "bite":
			return -9.0
		_:
			return -6.5


# ------------------------------------------------------------------------------
# 16-bit PCM Procedural Waveform Generators
# ------------------------------------------------------------------------------

func _build_all_clips() -> void:
	if not _clips.is_empty():
		return
	_clips["plant"] = _synth_sweep(0.14, 190.0, 420.0, 0.45, 0.25)
	_clips["fusion"] = _synth_arpeggio(PackedFloat32Array([523.25, 659.25, 783.99, 987.77, 1046.5]), 0.075, 0.16, 0.55)
	_clips["shoot"] = _synth_sweep(0.085, 520.0, 175.0, 0.42, 0.18)
	_clips["hit"] = _synth_sweep(0.075, 310.0, 110.0, 0.35, 0.42)
	_clips["armor_hit"] = _synth_metallic(0.13, 980.0, 1470.0, 0.48)
	_clips["cone_hit"] = _synth_sweep(0.095, 420.0, 260.0, 0.42, 0.22)
	_clips["bite"] = _synth_noise_crunch(0.11, 240.0, 0.44)
	_clips["sun"] = _synth_arpeggio(PackedFloat32Array([880.0, 1318.5]), 0.055, 0.14, 0.48)
	_clips["explosion"] = _synth_explosion(0.50, false)
	_clips["sun_bomb"] = _synth_explosion(0.54, true)
	_clips["shovel"] = _synth_noise_crunch(0.16, 480.0, 0.42)
	_clips["mower"] = _synth_mower(0.45)
	_clips["vault"] = _synth_sweep(0.22, 220.0, 740.0, 0.46, 0.08)
	_clips["wave"] = _synth_horn(0.55)
	_clips["victory"] = _synth_arpeggio(PackedFloat32Array([523.25, 659.25, 783.99, 1046.5, 1318.5]), 0.10, 0.24, 0.55)
	_clips["defeat"] = _synth_arpeggio(PackedFloat32Array([392.0, 369.99, 349.23, 293.66]), 0.15, 0.24, 0.52)
	_clips["ui_click"] = _synth_sweep(0.055, 680.0, 440.0, 0.36, 0.08)
	_clips["error"] = _synth_sweep(0.15, 175.0, 120.0, 0.46, 0.16)
	_clips["arm"] = _synth_arpeggio(PackedFloat32Array([620.0, 930.0]), 0.06, 0.09, 0.42)
	_clips["heal"] = _synth_arpeggio(PackedFloat32Array([587.33, 739.99, 880.0]), 0.065, 0.12, 0.44)
	_clips["plant_food"] = _synth_arpeggio(PackedFloat32Array([440.0, 554.37, 659.25, 880.0, 1108.73, 1318.51]), 0.055, 0.22, 0.58)
	_clips["plant_food_drop"] = _synth_arpeggio(PackedFloat32Array([783.99, 1046.5, 1567.98]), 0.05, 0.16, 0.48)
	_clips["gatling_pea"] = _synth_sweep(0.055, 620.0, 210.0, 0.38, 0.22)
	_clips["iron_armor"] = _synth_metallic(0.22, 620.0, 1180.0, 0.54)
	_clips["ready_set"] = _synth_sweep(0.15, 340.0, 150.0, 0.50, 0.18)
	_clips["plant_go"] = _synth_arpeggio(PackedFloat32Array([523.25, 783.99, 1046.5]), 0.055, 0.20, 0.56)


func _create_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var n: int = samples.size()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n * 2)
	for i: int in range(n):
		var s_clamped: float = clampf(samples[i], -0.98, 0.98)
		var pcm: int = clampi(int(roundf(s_clamped * 32767.0)), -32768, 32767)
		var u16: int = pcm & 0xFFFF
		bytes[i * 2] = u16 & 0xFF
		bytes[i * 2 + 1] = (u16 >> 8) & 0xFF

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav


func _synth_sweep(duration: float, f0: float, f1: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	var rng_state: int = 1337
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(f0, f1, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env: float = sin(minf(t * 14.0, PI * 0.5)) * pow(1.0 - t, 1.55)
		rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
		var noise: float = (float(rng_state % 2001) / 1000.0) - 1.0
		var tone: float = sin(phase) * (1.0 - noise_mix) + noise * noise_mix
		buf[i] = tone * env * amp
	return _create_wav(buf)


func _synth_arpeggio(freqs: PackedFloat32Array, step_sec: float, tail_sec: float, amp: float) -> AudioStreamWAV:
	var total_sec: float = float(freqs.size()) * step_sec + tail_sec
	var count: int = maxi(int(total_sec * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	for n_i: int in range(freqs.size()):
		var start_idx: int = int(float(n_i) * step_sec * float(SAMPLE_RATE))
		var note_len: int = int((step_sec + tail_sec) * float(SAMPLE_RATE))
		var freq: float = freqs[n_i]
		for j: int in range(note_len):
			var idx: int = start_idx + j
			if idx >= count:
				break
			var nt: float = float(j) / float(maxi(note_len, 1))
			var env: float = minf(nt * 22.0, 1.0) * pow(1.0 - nt, 1.8)
			var ph: float = TAU * freq * float(j) / float(SAMPLE_RATE)
			var wave: float = sin(ph) * 0.72 + sin(ph * 2.0) * 0.22 + sin(ph * 3.0) * 0.06
			buf[idx] = clampf(buf[idx] + wave * env * amp * 0.65, -0.98, 0.98)
	return _create_wav(buf)


func _synth_metallic(duration: float, f1: float, f2: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		var env: float = pow(1.0 - t, 2.2)
		var v: float = sin(TAU * f1 * sec) * 0.50 + sin(TAU * f2 * sec) * 0.35 + sin(TAU * f2 * 1.414 * sec) * 0.15
		buf[i] = v * env * amp
	return _create_wav(buf)


func _synth_noise_crunch(duration: float, center_hz: float, amp: float) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng_state: int = 42421
	var lp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
		var n: float = (float(rng_state % 2001) / 1000.0) - 1.0
		lp = lerpf(lp, n, 0.28)
		var mod: float = 0.6 + 0.4 * sin(TAU * center_hz * float(i) / float(SAMPLE_RATE))
		var env: float = minf(t * 20.0, 1.0) * pow(1.0 - t, 1.4)
		buf[i] = lp * mod * env * amp
	return _create_wav(buf)


func _synth_explosion(duration: float, with_solar_chord: bool) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var rng_state: int = 99173
	var lp: float = 0.0
	var bass_phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		rng_state = (rng_state * 1103515245 + 12345) & 0x7FFFFFFF
		var n: float = (float(rng_state % 2001) / 1000.0) - 1.0
		lp = lerpf(lp, n, lerpf(0.38, 0.08, t))
		var bass_freq: float = lerpf(135.0, 38.0, t)
		bass_phase += TAU * bass_freq / float(SAMPLE_RATE)
		var env: float = minf(t * 45.0, 1.0) * pow(1.0 - t, 1.7)
		var val: float = (sin(bass_phase) * 0.55 + lp * 0.65) * env
		if with_solar_chord:
			var chime: float = (sin(TAU * 659.25 * sec) + sin(TAU * 987.77 * sec)) * 0.22 * pow(1.0 - t, 1.4)
			val += chime
		buf[i] = clampf(val * 0.85, -0.98, 0.98)
	return _create_wav(buf)


func _synth_mower(duration: float) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var freq: float = lerpf(65.0, 165.0, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var saw: float = fmod(phase / TAU, 1.0) * 2.0 - 1.0
		var env: float = minf(t * 14.0, 1.0) * (1.0 - maxf((t - 0.72) / 0.28, 0.0))
		buf[i] = (saw * 0.55 + sin(phase * 0.5) * 0.45) * env * 0.45
	return _create_wav(buf)


func _synth_horn(duration: float) -> AudioStreamWAV:
	var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	for i: int in range(count):
		var t: float = float(i) / float(count)
		var sec: float = float(i) / float(SAMPLE_RATE)
		var env: float = minf(t * 7.0, 1.0) * pow(1.0 - t, 1.1)
		var f: float = lerpf(164.81, 155.56, t)
		var wave: float = sin(TAU * f * sec) * 0.55 + sin(TAU * f * 2.0 * sec) * 0.28 + sin(TAU * f * 3.0 * sec) * 0.14
		buf[i] = wave * env * 0.52
	return _create_wav(buf)


## Synthesizes a light, cheerful 4-second looping plucked marimba & upright bass daytime groove.
func _synth_daytime_groove_loop() -> AudioStreamWAV:
	var duration: float = 4.0
	var count: int = int(duration * float(SAMPLE_RATE))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count)
	# 16 eighth-note steps (0.25s each) in bouncy C-major / A-minor backyard swing.
	var bass_notes: PackedFloat32Array = PackedFloat32Array([
		130.81, 0.0, 196.00, 0.0, 146.83, 0.0, 196.00, 0.0,
		164.81, 0.0, 196.00, 0.0, 146.83, 0.0, 196.00, 0.0,
	])
	var lead_notes: PackedFloat32Array = PackedFloat32Array([
		523.25, 0.0, 659.25, 587.33, 523.25, 0.0, 392.00, 440.00,
		523.25, 659.25, 783.99, 659.25, 587.33, 523.25, 440.00, 392.00,
	])
	var step_samples: int = int(0.25 * float(SAMPLE_RATE))
	for step_i: int in range(16):
		var start_idx: int = step_i * step_samples
		var bf: float = bass_notes[step_i]
		var lf: float = lead_notes[step_i]
		var note_len: int = mini(int(0.24 * float(SAMPLE_RATE)), count - start_idx)
		for j: int in range(note_len):
			var idx: int = start_idx + j
			var t: float = float(j) / float(maxi(note_len, 1))
			var sec: float = float(j) / float(SAMPLE_RATE)
			var s_val: float = buf[idx]
			if bf > 0.0:
				var benv: float = minf(t * 24.0, 1.0) * pow(1.0 - t, 1.8)
				s_val += (sin(TAU * bf * sec) * 0.75 + sin(TAU * bf * 2.0 * sec) * 0.25) * benv * 0.26
			if lf > 0.0:
				var lenv: float = minf(t * 36.0, 1.0) * pow(1.0 - t, 2.4)
				s_val += (sin(TAU * lf * sec) * 0.80 + sin(TAU * lf * 3.0 * sec) * 0.14) * lenv * 0.20
			buf[idx] = clampf(s_val, -0.95, 0.95)
	var wav: AudioStreamWAV = _create_wav(buf)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav
