extends Node

## Áudio 100% procedural (item 11): nenhum asset externo. SFX são
## sintetizados em runtime (tons com envelope, ruído filtrado por média
## móvel simples e arpejos curtos) e a música ambiente é um loop gerado
## por contexto (hub/preparação/boss), com crossfade entre dois players.
##
## Pool fixo de players + limite anti-spam por efeito e teto de vozes
## simultâneas do mesmo som: horda/habilidades não viram parede de ruído.
## Volumes/mute vêm do GameSettings (buses Master/SFX/Music).

const SAMPLE_RATE := 22050
const SFX_POOL_SIZE := 24
const MUSIC_SECONDS := 8.0

# id -> {kind, from, to, seconds, volume, min_interval_ms, max_voices, notes}
const SFX_DEFS := {
	"shoot": {"kind": "tone", "from": 880.0, "to": 420.0, "seconds": 0.11, "volume": 0.32, "min_interval_ms": 45, "max_voices": 4},
	"hit": {"kind": "noise", "from": 1800.0, "to": 700.0, "seconds": 0.07, "volume": 0.26, "min_interval_ms": 35, "max_voices": 5},
	"enemy_death": {"kind": "tone", "from": 340.0, "to": 70.0, "seconds": 0.22, "volume": 0.34, "min_interval_ms": 60, "max_voices": 4},
	"xp": {"kind": "tone", "from": 990.0, "to": 1480.0, "seconds": 0.09, "volume": 0.22, "min_interval_ms": 40, "max_voices": 4},
	"item": {"kind": "arp", "notes": [660.0, 880.0, 1320.0], "seconds": 0.28, "volume": 0.34, "min_interval_ms": 120, "max_voices": 2},
	"level_up": {"kind": "arp", "notes": [523.25, 659.25, 783.99, 1046.5], "seconds": 0.55, "volume": 0.42, "min_interval_ms": 250, "max_voices": 1},
	"choice": {"kind": "arp", "notes": [784.0, 1174.66], "seconds": 0.22, "volume": 0.36, "min_interval_ms": 100, "max_voices": 2},
	"purchase": {"kind": "arp", "notes": [880.0, 1108.73, 1318.51], "seconds": 0.38, "volume": 0.40, "min_interval_ms": 150, "max_voices": 1},
	"player_hurt": {"kind": "tone", "from": 220.0, "to": 110.0, "seconds": 0.20, "volume": 0.48, "min_interval_ms": 140, "max_voices": 2},
	"shield_hit": {"kind": "tone", "from": 620.0, "to": 930.0, "seconds": 0.14, "volume": 0.30, "min_interval_ms": 120, "max_voices": 2},
	"heal": {"kind": "arp", "notes": [587.33, 880.0], "seconds": 0.30, "volume": 0.32, "min_interval_ms": 200, "max_voices": 1},
	"dash": {"kind": "noise", "from": 500.0, "to": 1600.0, "seconds": 0.16, "volume": 0.26, "min_interval_ms": 120, "max_voices": 2},
	"jump": {"kind": "tone", "from": 240.0, "to": 520.0, "seconds": 0.12, "volume": 0.16, "min_interval_ms": 90, "max_voices": 2},
	"land": {"kind": "noise", "from": 850.0, "to": 170.0, "seconds": 0.14, "volume": 0.28, "min_interval_ms": 90, "max_voices": 2},
	"elite": {"kind": "arp", "notes": [392.0, 587.33, 392.0, 783.99], "seconds": 0.55, "volume": 0.42, "min_interval_ms": 400, "max_voices": 1},
	"event": {"kind": "arp", "notes": [659.25, 987.77, 659.25], "seconds": 0.42, "volume": 0.38, "min_interval_ms": 400, "max_voices": 1},
	"boss_warning": {"kind": "tone", "from": 196.0, "to": 196.0, "seconds": 0.30, "volume": 0.46, "min_interval_ms": 500, "max_voices": 1},
	"boss_spawn": {"kind": "arp", "notes": [130.81, 196.0, 261.63, 392.0], "seconds": 0.80, "volume": 0.50, "min_interval_ms": 600, "max_voices": 1},
	"boss_attack": {"kind": "noise", "from": 300.0, "to": 900.0, "seconds": 0.20, "volume": 0.30, "min_interval_ms": 220, "max_voices": 2},
	"boss_phase": {"kind": "arp", "notes": [261.63, 311.13, 392.0, 622.25], "seconds": 0.70, "volume": 0.48, "min_interval_ms": 600, "max_voices": 1},
	"victory": {"kind": "arp", "notes": [523.25, 659.25, 783.99, 1046.5, 1318.51], "seconds": 1.0, "volume": 0.48, "min_interval_ms": 800, "max_voices": 1},
	"defeat": {"kind": "arp", "notes": [392.0, 329.63, 261.63, 196.0], "seconds": 1.0, "volume": 0.46, "min_interval_ms": 800, "max_voices": 1},
	"ui_click": {"kind": "tone", "from": 740.0, "to": 980.0, "seconds": 0.06, "volume": 0.20, "min_interval_ms": 50, "max_voices": 3},
	"pause": {"kind": "tone", "from": 520.0, "to": 390.0, "seconds": 0.12, "volume": 0.26, "min_interval_ms": 150, "max_voices": 1},
}

var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _player_sfx_id: Dictionary = {}
var _last_played_ms: Dictionary = {}
var _active_voices: Dictionary = {}
var play_counts: Dictionary = {}

var _music_players: Array[AudioStreamPlayer] = []
var _music_active_index: int = 0
var _music_context: String = ""
var _music_terrain_index: int = 0
var _music_fade: float = 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	_build_sfx_pool()
	_build_music_players()
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null:
		settings.call("apply_all")
		if settings.has_signal("settings_changed"):
			settings.settings_changed.connect(func(_key: String):
				settings.call("apply_all")
			)
	if get_tree().root != null:
		get_tree().root.close_requested.connect(stop_all)
	set_music_context("hub", 0)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_EXIT_TREE]:
		stop_all()


func _exit_tree() -> void:
	stop_all()
	_streams.clear()
	_music_streams.clear()


## Para SFX e música (quit sem vazamento de playback).
func stop_all() -> void:
	for player in _players:
		player.stop()
		player.stream = null
	for player in _music_players:
		player.stop()
		player.stream = null


func _process(delta: float) -> void:
	if _music_fade < 1.0:
		_music_fade = minf(1.0, _music_fade + delta / 0.7)
		_apply_music_volumes()


func sfx_ids() -> Array:
	return SFX_DEFS.keys()


func stream_for(sfx_id: String) -> AudioStreamWAV:
	if not _streams.has(sfx_id):
		if not SFX_DEFS.has(sfx_id):
			return null
		_streams[sfx_id] = _synthesize_sfx(SFX_DEFS[sfx_id])
	return _streams[sfx_id]


func music_stream_for(context: String) -> AudioStreamWAV:
	var key := _music_key(context)
	if not _music_streams.has(key):
		_music_streams[key] = _synthesize_music(key)
	return _music_streams[key]


## Toca um efeito respeitando anti-spam e teto de vozes. Retorna false se
## o efeito foi descartado (spam/teto/id desconhecido).
func play_sfx(sfx_id: String, pitch_scale: float = 1.0, volume_db: float = 0.0) -> bool:
	if not SFX_DEFS.has(sfx_id):
		return false
	var def: Dictionary = SFX_DEFS[sfx_id]
	var now := Time.get_ticks_msec()
	var min_interval := int(def.get("min_interval_ms", 0))
	if now - int(_last_played_ms.get(sfx_id, -100000)) < min_interval:
		return false
	if int(_active_voices.get(sfx_id, 0)) >= int(def.get("max_voices", 4)):
		return false
	var player := _free_player()
	if player == null:
		return false
	_last_played_ms[sfx_id] = now
	_active_voices[sfx_id] = int(_active_voices.get(sfx_id, 0)) + 1
	_player_sfx_id[player.get_instance_id()] = sfx_id
	player.stream = stream_for(sfx_id)
	player.pitch_scale = clampf(pitch_scale, 0.5, 2.0)
	player.volume_db = volume_db
	player.play()
	play_counts[sfx_id] = int(play_counts.get(sfx_id, 0)) + 1
	return true


## Contexto musical: "hub", "preparation" ou "boss". O índice do terreno
## muda levemente o tom para cada floresta soar um pouco diferente.
func set_music_context(context: String, terrain_index: int = 0) -> void:
	var key := _music_key(context)
	if key == _music_context and terrain_index == _music_terrain_index \
			and (_music_players[_music_active_index].playing or _is_headless()):
		return
	_music_context = key
	_music_terrain_index = terrain_index
	var next_index := 1 - _music_active_index
	var next_player := _music_players[next_index]
	next_player.stream = music_stream_for(key)
	next_player.pitch_scale = (0.94 + 0.04 * float(clampi(terrain_index, 0, 3))) \
		* (1.04 if key == "boss" else 1.0)
	# Driver dummy headless: gera/atribui o loop e mantém contexto/crossfade,
	# mas não inicia playback (evita vazamento de AudioStreamPlayback no quit).
	if not _is_headless():
		next_player.play()
	_music_active_index = next_index
	_music_fade = 0.0
	_apply_music_volumes()


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


func music_context() -> String:
	return _music_context


func active_voice_count(sfx_id: String = "") -> int:
	if sfx_id.is_empty():
		var total := 0
		for key in _active_voices:
			total += int(_active_voices[key])
		return total
	return int(_active_voices.get(sfx_id, 0))


func _music_key(context: String) -> String:
	return context if context in ["hub", "preparation", "boss"] else "hub"


func _ensure_buses() -> void:
	for bus_name in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus_name)
			AudioServer.set_bus_send(index, "Master")


func _build_sfx_pool() -> void:
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer%d" % i
		player.bus = "SFX"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.finished.connect(_on_player_finished.bind(player))
		player.tree_exiting.connect(player.stop)
		add_child(player)
		_players.append(player)


func _build_music_players() -> void:
	for i in range(2):
		var player := AudioStreamPlayer.new()
		player.name = "MusicPlayer%d" % i
		player.bus = "Music"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.volume_db = -40.0
		player.tree_exiting.connect(player.stop)
		add_child(player)
		_music_players.append(player)


func _free_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
			return player
	return null


func _on_player_finished(player: AudioStreamPlayer) -> void:
	var sfx_id := str(_player_sfx_id.get(player.get_instance_id(), ""))
	if not sfx_id.is_empty():
		_active_voices[sfx_id] = maxi(0, int(_active_voices.get(sfx_id, 1)) - 1)
		_player_sfx_id.erase(player.get_instance_id())


func _apply_music_volumes() -> void:
	for i in range(_music_players.size()):
		var target := -11.0 if i == _music_active_index else -40.0
		var from := -40.0 if i == _music_active_index else -11.0
		_music_players[i].volume_db = lerpf(from, target, _music_fade)
		if i != _music_active_index and _music_fade >= 1.0 and _music_players[i].playing:
			_music_players[i].stop()


# ------------------------------------------------------------- síntese SFX

func _synthesize_sfx(def: Dictionary) -> AudioStreamWAV:
	var seconds := float(def.get("seconds", 0.2))
	var frames := int(seconds * SAMPLE_RATE)
	var volume := float(def.get("volume", 0.35))
	var kind := str(def.get("kind", "tone"))
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var phase := 0.0
	var noise_state := 22222
	var noise_smooth := 0.0
	for i in range(frames):
		var t := float(i) / SAMPLE_RATE
		var progress := float(i) / maxf(1.0, float(frames - 1))
		var envelope := _envelope(progress)
		var value := 0.0
		match kind:
			"noise":
				noise_state = int((noise_state * 1103515245 + 12345) & 0x7fffffff)
				var raw := float(noise_state % 20000) / 10000.0 - 1.0
				# Média móvel simples: ruído menos áspero, com "cor" pelo
				# coeficiente variando entre from/to (aproximação de filtro).
				var cutoff := lerpf(float(def.get("from", 800.0)), float(def.get("to", 800.0)), progress)
				var alpha := clampf(cutoff / 6000.0, 0.03, 0.65)
				noise_smooth += alpha * (raw - noise_smooth)
				value = noise_smooth * 1.7
			"arp":
				var notes: Array = def.get("notes", [660.0])
				var note_index := mini(notes.size() - 1, int(progress * notes.size()))
				var note_progress := progress * notes.size() - float(note_index)
				var freq := float(notes[note_index])
				phase += TAU * freq / SAMPLE_RATE
				value = (sin(phase) + 0.35 * sin(phase * 2.0)) * _envelope(note_progress)
				envelope = 1.0 - progress * 0.35
			_:
				var freq := lerpf(float(def.get("from", 660.0)), float(def.get("to", 660.0)), progress)
				phase += TAU * freq / SAMPLE_RATE
				value = sin(phase) + 0.28 * sin(phase * 2.0) + 0.10 * sin(phase * 3.0)
		samples[i] = clampf(value * envelope * volume, -0.95, 0.95)
	return _wav_from_samples(samples, false)


func _envelope(progress: float) -> float:
	var attack := clampf(progress / 0.08, 0.0, 1.0)
	var decay := pow(1.0 - progress, 1.6)
	return attack * decay


# ----------------------------------------------------------- síntese música

func _synthesize_music(context: String) -> AudioStreamWAV:
	# Progressões simples e loopáveis; preparação/boss ganham pulso e
	# arpejo mais denso. Tudo senoidal/triangular suave para não irritar.
	var chords: Array = []
	var melody: Array = []
	var pulse := 0.0
	match context:
		"preparation":
			chords = [[146.83, 220.0, 293.66], [116.54, 174.61, 233.08], [174.61, 261.63, 349.23], [130.81, 196.0, 261.63]]
			melody = [587.33, 0.0, 698.46, 587.33, 466.16, 0.0, 587.33, 698.46, 698.46, 0.0, 880.0, 698.46, 523.25, 0.0, 587.33, 783.99]
			pulse = 0.16
		"boss":
			chords = [[146.83, 220.0, 277.18], [155.56, 233.08, 311.13], [116.54, 174.61, 233.08], [110.0, 164.81, 220.0]]
			melody = [587.33, 622.25, 587.33, 466.16, 622.25, 0.0, 739.99, 622.25, 466.16, 587.33, 698.46, 587.33, 440.0, 554.37, 659.25, 880.0]
			pulse = 0.24
		_:
			chords = [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 196.0, 261.63], [196.0, 246.94, 293.66]]
			melody = [440.0, 0.0, 523.25, 0.0, 349.23, 0.0, 440.0, 0.0, 392.0, 0.0, 523.25, 0.0, 493.88, 0.0, 587.33, 0.0]
			pulse = 0.05
	var frames := int(MUSIC_SECONDS * SAMPLE_RATE)
	var samples := PackedFloat32Array()
	samples.resize(frames)
	var chord_seconds := MUSIC_SECONDS / chords.size()
	var step_seconds := MUSIC_SECONDS / melody.size()
	var noise_state := 987654
	for i in range(frames):
		var t := float(i) / SAMPLE_RATE
		var chord_index := mini(chords.size() - 1, int(t / chord_seconds))
		var chord: Array = chords[chord_index]
		var value := 0.0
		for note in chord:
			var freq := float(note)
			value += 0.16 * sin(TAU * freq * t) + 0.05 * sin(TAU * freq * 2.0 * t)
		# Baixo na fundamental do acorde.
		value += 0.20 * sin(TAU * float(chord[0]) * 0.5 * t)
		# Melodia com envelope por passo.
		var step_index := mini(melody.size() - 1, int(t / step_seconds))
		var melody_freq := float(melody[step_index])
		if melody_freq > 0.0:
			var step_progress := fmod(t, step_seconds) / step_seconds
			value += 0.20 * sin(TAU * melody_freq * t) * _envelope(step_progress)
		# Pulso/hat discreto em colcheias.
		if pulse > 0.0:
			var beat_progress := fmod(t, 0.25) / 0.25
			noise_state = int((noise_state * 1103515245 + 12345) & 0x7fffffff)
			var raw := float(noise_state % 20000) / 10000.0 - 1.0
			value += pulse * raw * pow(1.0 - beat_progress, 3.0) * 0.35
		# Crossfade de loop nas bordas para não clicar.
		var edge := minf(t, MUSIC_SECONDS - t)
		var loop_fade := clampf(edge / 0.25, 0.0, 1.0)
		samples[i] = clampf(value * 0.62 * loop_fade, -0.9, 0.9)
	return _wav_from_samples(samples, true)


func _wav_from_samples(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var value := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		if value < 0:
			value += 65536
		data[i * 2] = value & 0xff
		data[i * 2 + 1] = (value >> 8) & 0xff
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream
