class_name FightAudio
extends Node

const POOL_SIZE: int = 8
const MIX_RATE: float = 22050.0
const BUFFER_LENGTH: float = 0.25
const VOICE_DIR: String = "res://assets/audio/"

enum SoundType {
	NONE,
	HIT_LIGHT,
	HIT_HEAVY,
	BLOCK,
	CHI_BLAST,
	GONG,
	WHOOSH,
	KO,
}

var _players: Array[AudioStreamPlayer] = []
var _voices: Array[Dictionary] = []
var _next_slot: int = 0
var _announcer_player: AudioStreamPlayer = null
var _shout_player: AudioStreamPlayer = null
var _voice_cache: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_pool()
	_build_voice_players()


func _build_pool() -> void:
	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		var generator := AudioStreamGenerator.new()
		generator.mix_rate = MIX_RATE
		generator.buffer_length = BUFFER_LENGTH
		player.stream = generator
		player.volume_db = -3.0
		add_child(player)
		_players.append(player)
		_voices.append({
			"active": false,
			"type": SoundType.NONE,
			"sample": 0,
			"total_samples": 0,
			"phase": 0.0,
			"phase2": 0.0,
			"lp": 0.0,
			"hp_prev": 0.0,
			"seed_offset": 0.0,
			"tail_timer": 0.0,
			"volume": 1.0,
		})


func _build_voice_players() -> void:
	_announcer_player = AudioStreamPlayer.new()
	_announcer_player.name = "AnnouncerVoice"
	_announcer_player.volume_db = 0.0
	add_child(_announcer_player)

	_shout_player = AudioStreamPlayer.new()
	_shout_player.name = "ShoutVoice"
	_shout_player.volume_db = -1.5
	add_child(_shout_player)


func _load_voice_stream(clip_name: String) -> AudioStream:
	if _voice_cache.has(clip_name):
		return _voice_cache[clip_name] as AudioStream
	var path: String = VOICE_DIR + clip_name + ".wav"
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	var stream: AudioStream = res as AudioStream
	if stream != null:
		_voice_cache[clip_name] = stream
	return stream


func play_announcer(clip_name: String) -> void:
	if _announcer_player == null:
		return
	var stream: AudioStream = _load_voice_stream(clip_name)
	if stream == null:
		return
	_announcer_player.stop()
	_announcer_player.stream = stream
	_announcer_player.pitch_scale = 1.0
	_announcer_player.play()


func play_kiai(heavy: bool = false) -> void:
	if _shout_player == null:
		return
	var clip_name: String = "kiai_1" if _rng.randi() % 2 == 0 else "kiai_2"
	var stream: AudioStream = _load_voice_stream(clip_name)
	if stream == null:
		return
	_shout_player.stop()
	_shout_player.stream = stream
	_shout_player.pitch_scale = _rng.randf_range(0.94, 1.02) if heavy else _rng.randf_range(0.98, 1.08)
	_shout_player.volume_db = -0.5 if heavy else -2.5
	_shout_player.play()


func play_chi_voice() -> void:
	if _shout_player == null:
		return
	var stream: AudioStream = _load_voice_stream("chi_blast")
	if stream == null:
		return
	_shout_player.stop()
	_shout_player.stream = stream
	_shout_player.pitch_scale = 1.0
	_shout_player.volume_db = -1.0
	_shout_player.play()


func play_intro_quote(player_id: int) -> void:
	if _shout_player == null:
		return
	var clip_name: String = "intro_liang" if player_id == 1 else "intro_shen"
	var stream: AudioStream = _load_voice_stream(clip_name)
	if stream == null:
		return
	_shout_player.stop()
	_shout_player.stream = stream
	_shout_player.pitch_scale = 1.0
	_shout_player.volume_db = -1.0
	_shout_player.play()


func play_hit(heavy: bool) -> void:
	if heavy:
		_trigger(SoundType.HIT_HEAVY, 0.34, 0.95)
	else:
		_trigger(SoundType.HIT_LIGHT, 0.17, 0.85)


func play_block() -> void:
	_trigger(SoundType.BLOCK, 0.16, 0.85)


func play_chi_blast() -> void:
	_trigger(SoundType.CHI_BLAST, 0.65, 0.82)


func play_gong() -> void:
	_trigger(SoundType.GONG, 2.6, 0.88)


func play_whoosh() -> void:
	_trigger(SoundType.WHOOSH, 0.19, 0.62)


func play_ko() -> void:
	_trigger(SoundType.KO, 2.9, 0.98)


func _trigger(sound_type: SoundType, duration: float, volume: float) -> void:
	if _players.is_empty():
		return

	var slot: int = _acquire_slot()
	var player: AudioStreamPlayer = _players[slot]
	var voice: Dictionary = _voices[slot]

	player.stop()
	player.play()

	voice["active"] = true
	voice["type"] = sound_type
	voice["sample"] = 0
	voice["total_samples"] = maxi(1, int(duration * MIX_RATE))
	voice["phase"] = 0.0
	voice["phase2"] = 0.0
	voice["lp"] = 0.0
	voice["hp_prev"] = 0.0
	voice["seed_offset"] = _rng.randf_range(0.95, 1.05)
	voice["tail_timer"] = 0.0
	voice["volume"] = volume

	# Prime buffer immediately for zero-latency attack
	_fill_voice(slot)


func _acquire_slot() -> int:
	for i in range(POOL_SIZE):
		var idx: int = (_next_slot + i) % POOL_SIZE
		if not bool(_voices[idx]["active"]):
			_next_slot = (idx + 1) % POOL_SIZE
			return idx
	var chosen: int = _next_slot
	_next_slot = (_next_slot + 1) % POOL_SIZE
	return chosen


func _process(delta: float) -> void:
	for i in range(POOL_SIZE):
		var voice: Dictionary = _voices[i]
		if not bool(voice["active"]):
			continue
		if int(voice["sample"]) < int(voice["total_samples"]):
			_fill_voice(i)
		else:
			voice["tail_timer"] = float(voice["tail_timer"]) + delta
			if float(voice["tail_timer"]) >= BUFFER_LENGTH:
				voice["active"] = false
				_players[i].stop()


func _fill_voice(slot: int) -> void:
	var player: AudioStreamPlayer = _players[slot]
	var playback: AudioStreamGeneratorPlayback = player.get_stream_playback() as AudioStreamGeneratorPlayback
	if playback == null:
		return

	var frames_available: int = playback.get_frames_available()
	if frames_available <= 0:
		return

	var voice: Dictionary = _voices[slot]
	var sample_idx: int = int(voice["sample"])
	var total: int = int(voice["total_samples"])
	var remaining: int = total - sample_idx
	var to_push: int = mini(frames_available, remaining)
	var sound_type: SoundType = int(voice["type"]) as SoundType
	var pitch_jit: float = float(voice["seed_offset"])
	var vol: float = float(voice["volume"])

	for _i in range(to_push):
		var t: float = float(sample_idx) / MIX_RATE
		var progress: float = float(sample_idx) / float(total)
		var s: float = _synthesize_sample(sound_type, t, progress, pitch_jit, voice) * vol
		s = clampf(s, -0.95, 0.95)
		playback.push_frame(Vector2(s, s))
		sample_idx += 1

	voice["sample"] = sample_idx


func _synthesize_sample(
	sound_type: SoundType,
	t: float,
	progress: float,
	pitch_jit: float,
	voice: Dictionary
) -> float:
	match sound_type:
		SoundType.HIT_LIGHT:
			var freq: float = lerpf(155.0, 52.0, minf(t * 14.0, 1.0)) * pitch_jit
			voice["phase"] = float(voice["phase"]) + TAU * freq / MIX_RATE
			var thump: float = sin(float(voice["phase"])) * exp(-t * 28.0) * 0.72
			var noise: float = _rng.randf_range(-1.0, 1.0)
			var lp: float = float(voice["lp"]) + 0.36 * (noise - float(voice["lp"]))
			voice["lp"] = lp
			var slap: float = lp * exp(-t * 42.0) * 0.68
			return tanh((thump + slap) * 1.25)

		SoundType.HIT_HEAVY:
			var freq: float = lerpf(120.0, 34.0, minf(t * 9.0, 1.0)) * pitch_jit
			voice["phase"] = float(voice["phase"]) + TAU * freq / MIX_RATE
			var body: float = sin(float(voice["phase"])) * exp(-t * 14.0) * 0.90
			var punch_freq: float = lerpf(245.0, 78.0, minf(t * 12.0, 1.0)) * pitch_jit
			voice["phase2"] = float(voice["phase2"]) + TAU * punch_freq / MIX_RATE
			var punch: float = sin(float(voice["phase2"])) * exp(-t * 22.0) * 0.42
			var noise: float = _rng.randf_range(-1.0, 1.0)
			var lp: float = float(voice["lp"]) + 0.44 * (noise - float(voice["lp"]))
			voice["lp"] = lp
			var crack: float = lp * exp(-t * 26.0) * 0.76
			return tanh((body + punch + crack) * 1.45)

		SoundType.BLOCK:
			var env: float = exp(-t * 30.0)
			var tone1: float = sin(TAU * 690.0 * pitch_jit * t) * 0.42
			var tone2: float = sin(TAU * 1440.0 * pitch_jit * t) * 0.30 * exp(-t * 42.0)
			var tone3: float = sin(TAU * 2210.0 * pitch_jit * t) * 0.16 * exp(-t * 60.0)
			var click: float = _rng.randf_range(-1.0, 1.0) * exp(-t * 95.0) * 0.40
			return (tone1 + tone2 + tone3) * env + click

		SoundType.CHI_BLAST:
			var env: float = sin(clampf(progress, 0.0, 1.0) * PI)
			var sweep: float = lerpf(145.0, 560.0, pow(progress, 0.72)) * pitch_jit
			voice["phase"] = float(voice["phase"]) + TAU * sweep / MIX_RATE
			var shimmer: float = 0.78 + 0.22 * sin(TAU * 19.0 * t)
			var resonant: float = sin(float(voice["phase"])) * env * shimmer * 0.48
			var harmonic: float = sin(float(voice["phase"]) * 2.01) * env * 0.22
			var noise: float = _rng.randf_range(-1.0, 1.0)
			var cutoff: float = lerpf(0.08, 0.38, progress)
			var lp: float = float(voice["lp"]) + cutoff * (noise - float(voice["lp"]))
			voice["lp"] = lp
			var whoosh: float = lp * env * 0.55
			return tanh((resonant + harmonic + whoosh) * 1.2)

		SoundType.GONG:
			var attack: float = minf(t * 45.0, 1.0)
			var mallet: float = _rng.randf_range(-1.0, 1.0) * exp(-t * 55.0) * 0.28
			var p: float = pitch_jit
			var g1: float = (sin(TAU * 98.0 * p * t) + 0.55 * sin(TAU * 99.6 * p * t)) * exp(-t * 1.05) * 0.36
			var g2: float = sin(TAU * 146.4 * p * t) * exp(-t * 1.35) * 0.24
			var g3: float = sin(TAU * 196.8 * p * t) * exp(-t * 1.70) * 0.20
			var g4: float = sin(TAU * 268.2 * p * t) * exp(-t * 2.15) * 0.14
			var g5: float = sin(TAU * 341.0 * p * t) * exp(-t * 2.75) * 0.10
			var g6: float = sin(TAU * 462.5 * p * t) * exp(-t * 3.55) * 0.07
			var shimmer: float = 0.90 + 0.10 * sin(TAU * 3.8 * t)
			return tanh(((g1 + g2 + g3 + g4 + g5 + g6) * attack * shimmer + mallet) * 1.15)

		SoundType.WHOOSH:
			var env: float = sin(clampf(progress, 0.0, 1.0) * PI)
			env = env * env
			var noise: float = _rng.randf_range(-1.0, 1.0)
			var cutoff: float = lerpf(0.06, 0.34, sin(progress * PI))
			var lp: float = float(voice["lp"]) + cutoff * (noise - float(voice["lp"]))
			voice["lp"] = lp
			var air_freq: float = lerpf(240.0, 520.0, progress) * pitch_jit
			voice["phase"] = float(voice["phase"]) + TAU * air_freq / MIX_RATE
			var whistle: float = sin(float(voice["phase"])) * env * 0.14
			return (lp * env * 0.72) + whistle

		SoundType.KO:
			var sub_freq: float = lerpf(92.0, 26.0, minf(t * 5.0, 1.0)) * pitch_jit
			voice["phase"] = float(voice["phase"]) + TAU * sub_freq / MIX_RATE
			var boom: float = sin(float(voice["phase"])) * exp(-t * 5.5) * 0.85
			var crack: float = _rng.randf_range(-1.0, 1.0) * exp(-t * 28.0) * 0.55
			var p: float = pitch_jit
			var g_attack: float = minf(t * 20.0, 1.0)
			var g1: float = (sin(TAU * 82.4 * p * t) + 0.5 * sin(TAU * 83.9 * p * t)) * exp(-t * 0.90) * 0.34
			var g2: float = sin(TAU * 123.5 * p * t) * exp(-t * 1.25) * 0.22
			var g3: float = sin(TAU * 165.6 * p * t) * exp(-t * 1.60) * 0.16
			var g4: float = sin(TAU * 228.0 * p * t) * exp(-t * 2.10) * 0.12
			var g5: float = sin(TAU * 309.5 * p * t) * exp(-t * 2.75) * 0.08
			var gong: float = (g1 + g2 + g3 + g4 + g5) * g_attack
			return tanh((boom + crack + gong) * 1.25)

	return 0.0
