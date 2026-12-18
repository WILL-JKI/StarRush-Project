extends Node3D
class_name DanceSisters
## Aurelia & Serena — Irmãs da Dança.
##
## Duas barras de vida e estilos próprios:
## - Aurelia (31000 HP) é a duelista corpo a corpo da fase 1.
## - Aos 50% do HP de Aurelia, Serena (26000 HP) entra como maga à distância.
## - Na fase 2 a coreografia alterna melee, magia e ataques combinados.
## - Cada irmã pode cair separadamente; o boss só é derrotado quando as duas
##   caem. A sobrevivente continua no seu estilo solo.

signal health_changed(current_hp: float, max_hp: float)
signal health_bars_changed
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

const SisterActor := preload("res://bosses/dance_sisters/dance_sister_actor.gd")
const NeedleProjectile := preload("res://bosses/dance_sisters/needle_projectile.gd")
const Telegraph := preload("res://bosses/dance_sisters/dance_telegraph.gd")

const AURELIA := 0
const SERENA := 1
const AURELIA_ACCENT := Color(0.16, 0.92, 0.74)
const AURELIA_SECONDARY := Color(0.98, 0.76, 0.30)
const SERENA_ACCENT := Color(1.0, 0.38, 0.66)
const SERENA_SECONDARY := Color(0.72, 0.58, 1.0)

@export_group("Health")
@export var aurelia_max_hp: float = 31000.0
@export var serena_max_hp: float = 26000.0
@export var phase2_aurelia_threshold: float = 0.50
@export_group("Combat")
@export var aurelia_contact_damage: float = 12.0
@export var serena_contact_damage: float = 8.0
@export var lunge_damage: float = 18.0
@export var slam_damage: float = 24.0
@export var spell_damage: float = 9.0
@export var spell_speed: float = 25.0
@export var rune_damage: float = 16.0
@export var arena_bounds: float = 56.0

var _max_hp: Array[float] = [31000.0, 26000.0]
var _hp: Array[float] = [31000.0, 26000.0]
var _alive: Array[bool] = [true, true]
var _health_multiplier: float = 1.0

# Contrato genérico agregado para DevMode/compatibilidade. O HUD usa
# get_health_bars() para mostrar as duas barras reais.
var max_hp: float:
	get:
		return _max_hp[0] + _max_hp[1]
	set(value):
		if value <= 0.0:
			return
		var old_total := maxf(1.0, _max_hp[0] + _max_hp[1])
		var ratio := value / old_total
		for i in range(2):
			_max_hp[i] *= ratio
			_hp[i] = clampf(_hp[i] * ratio, 0.0, _max_hp[i])
		_emit_health()

var current_hp: float:
	get:
		return _hp[0] + _hp[1]
	set(value):
		var total_max := maxf(1.0, max_hp)
		var ratio := clampf(value / total_max, 0.0, 1.0)
		for i in range(2):
			_hp[i] = _max_hp[i] * ratio
			_alive[i] = _hp[i] > 0.0
		_emit_health()

var _phase: int = 1
var _serena_entered: bool = false
var _defeated: bool = false
var _transitioning: bool = false
var _actors: Array = []
var _telegraphs: Array = []
var _effects: Array[Dictionary] = []
var _player: Node3D
var _steps: Array[Dictionary] = []
var _step_index: int = -1
var _step_timer: float = 0.0
var _step_started: bool = false
var _attack_queue: Array[String] = []
var _last_attack: String = ""
var _contact_cooldowns: Array[float] = [0.0, 0.0]
var _attack_hit_done: bool = false
var _time: float = 0.0


func _ready() -> void:
	add_to_group("boss")
	_max_hp = [aurelia_max_hp, serena_max_hp]
	_hp = [aurelia_max_hp, serena_max_hp]
	_build_actors()
	_build_telegraphs()
	_find_player()
	reset_boss()


func get_health_bars() -> Array:
	return [
		{
			"label": "AURELIA",
			"current": _hp[AURELIA],
			"max": _max_hp[AURELIA],
			"color": AURELIA_ACCENT,
			"visible": true,
		},
		{
			"label": "SERENA",
			"current": _hp[SERENA],
			"max": _max_hp[SERENA],
			"color": SERENA_ACCENT,
			"visible": _serena_entered,
		},
	]


func apply_health_multiplier(multiplier: float) -> void:
	if multiplier <= 0.0:
		return
	_health_multiplier = multiplier
	_max_hp = [aurelia_max_hp * multiplier, serena_max_hp * multiplier]
	_hp = [_max_hp[0], _max_hp[1]]
	_alive = [true, true]
	_emit_health()


func reset_boss() -> void:
	_phase = 1
	_serena_entered = false
	_defeated = false
	_transitioning = false
	_hp = [_max_hp[0], _max_hp[1]]
	_alive = [true, true]
	_attack_queue.clear()
	_last_attack = ""
	_contact_cooldowns = [0.0, 0.0]
	_clear_projectiles()
	_hide_telegraphs()
	_clear_effects()
	_clear_player_root()

	if _actors.size() == 2:
		var aurelia: Node3D = _actors[AURELIA]
		var serena: Node3D = _actors[SERENA]
		aurelia.visible = true
		serena.visible = true
		aurelia.global_position = Vector3(-4.0, 0.0, -18.0)
		aurelia.rotation = Vector3(0.0, 0.25, 0.0)
		aurelia.set_pose("bow")
		aurelia.set_active(true)
		serena.global_position = Vector3(11.0, 5.0, -33.0)
		serena.rotation = Vector3(0.0, -0.35, 0.0)
		serena.set_pose("observe")
		serena.set_active(false)

	_steps = [_step("wait", 0.85, "Reverência Inicial", {"pose_a": "bow", "pose_b": "observe"})]
	_step_index = -1
	_step_timer = 0.0
	_step_started = false
	phase_changed.emit(_phase)
	_emit_health()
	state_changed.emit("Reverência Inicial")


func force_phase_two() -> void:
	if _defeated or _phase >= 2:
		return
	_hp[AURELIA] = minf(_hp[AURELIA], _max_hp[AURELIA] * phase2_aurelia_threshold)
	_alive[AURELIA] = _hp[AURELIA] > 0.0
	_emit_health()
	_enter_phase_two()


func defeat_boss() -> void:
	if _defeated:
		return
	_hp = [0.0, 0.0]
	_alive = [false, false]
	_serena_entered = true
	_phase = 2
	phase_changed.emit(2)
	_emit_health()
	_enter_defeated()


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, hit_segment: Node3D = null) -> void:
	if _defeated or amount <= 0.0:
		return
	var idx := _actors.find(hit_segment) if hit_segment != null else -1
	if idx >= 0:
		if not _alive[idx] or hit_segment.get("is_active") == false:
			return
	else:
		# Dano genérico letal (DevMode antigo) derrota a dupla inteira.
		if amount >= current_hp:
			defeat_boss()
			return
		if _transitioning:
			return
		idx = _generic_damage_target()
		if idx < 0:
			return
	if _transitioning:
		return

	_hp[idx] = maxf(0.0, _hp[idx] - amount)
	if hit_segment != null and hit_segment.has_method("flash_hit"):
		hit_segment.flash_hit()
	var died := _hp[idx] <= 0.0 and _alive[idx]
	if died:
		_alive[idx] = false
	_emit_health()

	if not _alive[0] and not _alive[1]:
		_enter_defeated()
		return
	if _phase == 1 and _hp[AURELIA] <= _max_hp[AURELIA] * phase2_aurelia_threshold:
		if died and idx == AURELIA:
			_mark_sister_defeated(AURELIA)
		_enter_phase_two()
		return
	if died:
		_on_sister_death(idx)


func on_sister_contact(actor: Node3D, body: Node3D) -> void:
	if _defeated or _transitioning or body == null:
		return
	var idx := _actors.find(actor)
	if idx < 0 or not _alive[idx] or _contact_cooldowns[idx] > 0.0:
		return
	var step := _current_step()
	if not step.is_empty() and str(step.get("kind", "")) == "lunge" and _attack_hit_done:
		return
	_contact_cooldowns[idx] = 0.85
	_damage_player(aurelia_contact_damage if idx == AURELIA else serena_contact_damage, actor.global_position)


func _physics_process(delta: float) -> void:
	_time += delta
	for i in range(_contact_cooldowns.size()):
		_contact_cooldowns[i] = maxf(0.0, _contact_cooldowns[i] - delta)
	_update_effects(delta)
	if _player == null or not is_instance_valid(_player):
		_find_player()
	if _defeated:
		return
	_face_idle_actors(delta)

	if _step_index < 0 or _step_index >= _steps.size():
		if _steps.is_empty():
			_start_next_attack()
		if _steps.is_empty():
			return
		_step_index = 0
		_step_timer = 0.0
		_step_started = false

	var step := _steps[_step_index]
	if not _step_started:
		_begin_step(step)
		_step_started = true
		_step_timer = 0.0
	_step_timer += delta
	var duration := maxf(0.01, float(step.get("duration", 0.5)))
	var t := clampf(_step_timer / duration, 0.0, 1.0)
	_update_step(step, t, delta)
	if t >= 1.0:
		_finish_step(step)
		_step_index += 1
		_step_timer = 0.0
		_step_started = false
		if _step_index >= _steps.size():
			_steps.clear()
			_step_index = -1


func _emit_health() -> void:
	health_changed.emit(current_hp, max_hp)
	health_bars_changed.emit()


func _generic_damage_target() -> int:
	if _phase == 1:
		return AURELIA if _alive[AURELIA] else -1
	if _alive[AURELIA] and _alive[SERENA]:
		return AURELIA if _hp[AURELIA] >= _hp[SERENA] else SERENA
	return AURELIA if _alive[AURELIA] else (SERENA if _alive[SERENA] else -1)


func _build_actors() -> void:
	var aurelia = SisterActor.new()
	add_child(aurelia)
	aurelia.setup(self, "Aurelia", AURELIA_ACCENT, AURELIA_SECONDARY)
	_actors.append(aurelia)
	var serena = SisterActor.new()
	add_child(serena)
	serena.setup(self, "Serena", SERENA_ACCENT, SERENA_SECONDARY)
	_actors.append(serena)


func _build_telegraphs() -> void:
	for i in range(8):
		var telegraph = Telegraph.new()
		telegraph.name = "Telegraph%d" % i
		add_child(telegraph)
		_telegraphs.append(telegraph)


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D


func _player_pos() -> Vector3:
	if _player != null and is_instance_valid(_player):
		return _player.global_position
	return Vector3(0.0, 0.0, 22.0)


func _current_step() -> Dictionary:
	if _step_index >= 0 and _step_index < _steps.size():
		return _steps[_step_index]
	return {}


func _start_next_attack() -> void:
	if _transitioning or _defeated or not _steps.is_empty():
		return
	if _attack_queue.is_empty():
		var attacks: Array[String] = []
		if _phase == 1:
			attacks = ["melee_lunge", "melee_waltz", "melee_slam", "melee_orbit"]
		elif _alive[AURELIA] and _alive[SERENA]:
			attacks = [
				"melee_lunge", "serena_fan", "combined_root", "melee_waltz",
				"serena_runes", "call_response", "orbit_duet", "slam_runes",
			]
		elif _alive[AURELIA]:
			attacks = ["melee_lunge", "melee_waltz", "melee_slam", "melee_orbit"]
		elif _alive[SERENA]:
			attacks = ["serena_fan", "serena_runes", "serena_orbit", "serena_teleport"]
		attacks.shuffle()
		if attacks.size() > 1 and attacks[0] == _last_attack:
			var first := attacks[0]
			attacks[0] = attacks[1]
			attacks[1] = first
		_attack_queue = attacks
	if _attack_queue.is_empty():
		return
	var attack: String = str(_attack_queue.pop_front())
	_last_attack = attack
	_steps = _build_attack(attack)


func _build_attack(attack: String) -> Array[Dictionary]:
	match attack:
		"melee_lunge":
			return _build_melee_lunge()
		"melee_waltz":
			return _build_melee_waltz()
		"melee_slam":
			return _build_melee_slam()
		"melee_orbit":
			return _build_melee_orbit()
		"serena_fan":
			return _build_serena_fan()
		"serena_runes":
			return _build_serena_runes()
		"serena_orbit":
			return _build_serena_orbit()
		"serena_teleport":
			return _build_serena_teleport()
		"combined_root":
			return _build_combined_root()
		"call_response":
			return _build_call_response()
		"orbit_duet":
			return _build_orbit_duet()
		"slam_runes":
			return _build_slam_runes()
	return _build_melee_lunge() if _alive[AURELIA] else _build_serena_fan()


# --- Aurelia: corpo a corpo -------------------------------------------------

func _build_melee_lunge() -> Array[Dictionary]:
	state_changed.emit("Aurelia — Passo Cortante")
	var steps: Array[Dictionary] = [_reposition_actor(AURELIA, 17.0, 0.62)]
	var player := _player_pos()
	var start := _staging_actor(AURELIA, 17.0)
	var endpoint := _clamp_arena(player + _flat_dir(start, player) * 9.0)
	steps.append(_step("telegraph", 0.78, "Aurelia — Passo Cortante", {
		"pose_a": "windup", "line_a_from": start, "line_a_to": endpoint,
		"line_width": 2.35, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.38, "Aurelia — Passo Cortante", {
		"pose_a": "lunge", "move_a": true, "to_a": endpoint, "damage": lunge_damage,
	}))
	steps.append(_recover(0.95))
	return steps


func _build_melee_waltz() -> Array[Dictionary]:
	state_changed.emit("Aurelia — Valsa de Três Passos")
	var steps: Array[Dictionary] = [_reposition_actor(AURELIA, 14.0, 0.55)]
	var player := _player_pos()
	var previous := _staging_actor(AURELIA, 14.0)
	var side := _perp(_flat_dir(previous, player))
	for target in [player + side * -3.4, player + side * 3.8, player]:
		var endpoint := _clamp_arena(target + _flat_dir(previous, target) * 7.0)
		steps.append(_step("telegraph", 0.42, "Aurelia — Valsa de Três Passos", {
			"pose_a": "windup", "line_a_from": previous, "line_a_to": endpoint,
			"line_width": 2.0, "color_a": AURELIA_ACCENT,
		}))
		steps.append(_step("lunge", 0.30, "Aurelia — Valsa de Três Passos", {
			"pose_a": "lunge", "move_a": true, "to_a": endpoint, "damage": lunge_damage - 2.0,
		}))
		steps.append(_step("wait", 0.14, "Aurelia — Valsa de Três Passos", {"pose_a": "idle"}))
		previous = endpoint
	steps.append(_recover(0.95))
	return steps


func _build_melee_slam() -> Array[Dictionary]:
	state_changed.emit("Aurelia — Queda da Reverência")
	var steps: Array[Dictionary] = [_reposition_actor(AURELIA, 15.0, 0.55)]
	var center := _clamp_arena(_player_pos())
	steps.append(_step("telegraph", 0.85, "Aurelia — Queda da Reverência", {
		"pose_a": "leap", "circle_a": center, "circle_radius": 5.6, "color_a": AURELIA_SECONDARY,
	}))
	steps.append(_step("leap_slam", 0.58, "Aurelia — Queda da Reverência", {
		"pose_a": "leap", "move_a": true, "to_a": center, "arc_height": 7.0,
		"slam_actor": AURELIA, "slam_center": center, "slam_radius": 5.6,
		"keep_telegraphs": true, "color_a": AURELIA_SECONDARY,
	}))
	steps.append(_recover(1.15))
	return steps


func _build_melee_orbit() -> Array[Dictionary]:
	state_changed.emit("Aurelia — Círculo Cortante")
	var player := _player_pos()
	var start := _staging_actor(AURELIA, 13.0)
	var steps: Array[Dictionary] = [_reposition_actor(AURELIA, 13.0, 0.55)]
	var angle := atan2(start.z - player.z, start.x - player.x)
	var sweep := 2.25
	var orbit_end := _orbit_point(player, 13.0, angle + sweep)
	steps.append(_step("orbit", 1.35, "Aurelia — Círculo Cortante", {
		"pose_a": "spin", "orbit_a": true, "orbit_center": player,
		"orbit_radius_a": 13.0, "orbit_angle_a": angle, "orbit_sweep": sweep,
	}))
	var endpoint := _clamp_arena(player + _flat_dir(orbit_end, player) * 8.0)
	steps.append(_step("telegraph", 0.55, "Aurelia — Círculo Cortante", {
		"pose_a": "windup", "line_a_from": orbit_end, "line_a_to": endpoint,
		"line_width": 2.2, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.38, "Aurelia — Círculo Cortante", {
		"pose_a": "lunge", "move_a": true, "to_a": endpoint, "damage": lunge_damage,
	}))
	steps.append(_recover(0.95))
	return steps


# --- Serena: magia à distância ----------------------------------------------

func _build_serena_fan() -> Array[Dictionary]:
	state_changed.emit("Serena — Leque de Feitiços")
	var steps: Array[Dictionary] = [_reposition_actor(SERENA, 20.0, 0.58)]
	var player := _player_pos()
	var start := _staging_actor(SERENA, 20.0)
	var side := _perp(_flat_dir(start, player))
	steps.append(_step("telegraph", 0.58, "Serena — Leque de Feitiços", {
		"pose_b": "cast", "line_b_from": start, "line_b_to": player,
		"line_width": 0.55, "color_b": SERENA_ACCENT,
	}))
	for offset in [-4.4, -2.2, 0.0, 2.2, 4.4]:
		steps.append(_spell_step(player + side * offset + Vector3.UP * 1.15, 0.17))
	steps.append(_recover(0.9))
	return steps


func _build_serena_runes() -> Array[Dictionary]:
	state_changed.emit("Serena — Runas do Compasso")
	var steps: Array[Dictionary] = [_reposition_actor(SERENA, 20.0, 0.55)]
	var centers := _rune_centers(3)
	steps.append(_step("rune_telegraph", 1.05, "Serena — Runas do Compasso", {
		"pose_b": "cast", "rune_centers": centers, "rune_radius": 3.4, "color_b": SERENA_SECONDARY,
	}))
	steps.append(_step("rune_explode", 0.42, "Serena — Runas do Compasso", {
		"pose_b": "cast", "rune_centers": centers, "rune_radius": 3.4, "color_b": SERENA_SECONDARY,
	}))
	steps.append(_recover(0.95))
	return steps


func _build_serena_orbit() -> Array[Dictionary]:
	state_changed.emit("Serena — Órbita Arcana")
	var player := _player_pos()
	var start := _staging_actor(SERENA, 19.0)
	var steps: Array[Dictionary] = [_reposition_actor(SERENA, 19.0, 0.58)]
	var angle := atan2(start.z - player.z, start.x - player.x)
	steps.append(_step("orbit", 2.25, "Serena — Órbita Arcana", {
		"pose_b": "cast", "orbit_b": true, "orbit_center": player,
		"orbit_radius_b": 19.0, "orbit_angle_b": angle, "orbit_sweep": -2.7,
		"orbit_cast_actor": SERENA, "orbit_cast_times": [0.22, 0.52, 0.82], "orbit_cast_index": 0,
	}))
	steps.append(_recover(0.95))
	return steps


func _build_serena_teleport() -> Array[Dictionary]:
	state_changed.emit("Serena — Passo de Véu")
	var player := _player_pos()
	var current := (_actors[SERENA] as Node3D).global_position
	var away := _flat_dir(player, current)
	var side := _perp(away)
	var destination := _clamp_arena(player + (away * 0.35 + side * 0.94).normalized() * 20.0)
	var steps: Array[Dictionary] = []
	steps.append(_step("telegraph", 0.48, "Serena — Passo de Véu", {
		"pose_b": "cast", "circle_b": destination, "circle_radius": 2.2, "color_b": SERENA_SECONDARY,
	}))
	steps.append(_step("move", 0.38, "Serena — Passo de Véu", {
		"pose_b": "spin", "move_b": true, "to_b": destination, "arc_height": 3.2,
	}))
	var cast_side := _perp(_flat_dir(destination, player))
	for offset in [-2.4, 0.0, 2.4]:
		steps.append(_spell_step(player + cast_side * offset + Vector3.UP * 1.15, 0.18))
	steps.append(_recover(0.9))
	return steps


func _spell_step(target: Vector3, duration: float) -> Dictionary:
	return _step("throw", duration, "Serena — Feitiço", {
		"pose_b": "cast", "throw_actor": SERENA, "throw_target": target,
		"throw_color": SERENA_ACCENT, "throw_speed": spell_speed,
		"throw_damage": spell_damage, "throw_scale": 1.35, "throw_spin": 9.0,
	})


func _rune_centers(count: int) -> Array:
	var player := _player_pos()
	var side := _perp(_flat_dir((_actors[SERENA] as Node3D).global_position, player))
	var centers: Array = [_clamp_arena(player)]
	if count >= 2:
		centers.append(_clamp_arena(player + side * 6.2 + Vector3(0, 0, 2.0)))
	if count >= 3:
		centers.append(_clamp_arena(player - side * 6.2 + Vector3(0, 0, -2.0)))
	return centers


# --- Combinados --------------------------------------------------------------

func _build_combined_root() -> Array[Dictionary]:
	state_changed.emit("Prisão de Runas + Investida")
	var staging := _staging_duo_styles()
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.68)]
	var player := _player_pos()
	steps.append(_step("root_telegraph", 0.78, "Serena — Prisão de Runas", {
		"pose_a": "windup", "pose_b": "cast",
		"root_center": _clamp_arena(player), "root_radius": 3.3, "color_b": SERENA_ACCENT,
	}))
	steps.append(_step("root_apply", 0.05, "PRESO! Aperte Shift/Espaço/WASD 3x", {
		"pose_a": "windup", "pose_b": "cast",
		"root_center": _clamp_arena(player), "root_radius": 3.3, "color_b": SERENA_ACCENT,
	}))
	steps.append(_step("root_hold", 1.35, "PRESO! Solte-se antes da investida!", {
		"pose_a": "windup", "pose_b": "cast", "color_a": AURELIA_ACCENT, "color_b": SERENA_ACCENT,
	}))
	# O endpoint é capturado no início do root_hold em step["root_lunge_to"].
	steps.append(_step("root_lunge", 0.38, "Aurelia — Investida da Prisão", {
		"pose_a": "lunge", "pose_b": "cast", "damage": lunge_damage,
	}))
	steps.append(_recover(1.05))
	return steps


func _build_call_response() -> Array[Dictionary]:
	state_changed.emit("Chamada e Resposta — Lâmina e Magia")
	var staging := _staging_duo_styles()
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.62)]
	var player := _player_pos()
	var endpoint := _clamp_arena(player + _flat_dir(staging[AURELIA], player) * 8.0)
	steps.append(_step("telegraph", 0.46, "Chamada — Aurelia", {
		"pose_a": "windup", "pose_b": "cast", "line_a_from": staging[AURELIA],
		"line_a_to": endpoint, "line_width": 2.1, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.32, "Chamada — Aurelia", {
		"pose_a": "lunge", "pose_b": "cast", "move_a": true, "to_a": endpoint,
		"damage": lunge_damage - 1.0,
	}))
	var side := _perp(_flat_dir(staging[SERENA], player))
	for offset in [-2.6, 0.0, 2.6]:
		steps.append(_spell_step(player + side * offset + Vector3.UP * 1.15, 0.18))
	var second_endpoint := _clamp_arena(player + _flat_dir(endpoint, player) * 7.0)
	steps.append(_step("telegraph", 0.44, "Resposta — Aurelia", {
		"pose_a": "windup", "pose_b": "idle", "line_a_from": endpoint,
		"line_a_to": second_endpoint, "line_width": 2.1, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.32, "Resposta — Aurelia", {
		"pose_a": "lunge", "pose_b": "idle", "move_a": true, "to_a": second_endpoint,
		"damage": lunge_damage - 1.0,
	}))
	steps.append(_recover(1.0))
	return steps


func _build_orbit_duet() -> Array[Dictionary]:
	state_changed.emit("Órbita Espelhada — Lâmina e Magia")
	var player := _player_pos()
	var staging := _staging_duo_styles()
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.60)]
	var angle_a := atan2(staging[AURELIA].z - player.z, staging[AURELIA].x - player.x)
	var angle_b := atan2(staging[SERENA].z - player.z, staging[SERENA].x - player.x)
	var sweep := 2.35
	var orbit_end_a := _orbit_point(player, 13.0, angle_a + sweep)
	steps.append(_step("orbit", 1.75, "Órbita Espelhada — Lâmina e Magia", {
		"pose_a": "spin", "pose_b": "cast", "orbit_a": true, "orbit_b": true,
		"orbit_center": player, "orbit_radius_a": 13.0, "orbit_radius_b": 19.0,
		"orbit_angle_a": angle_a, "orbit_angle_b": angle_b, "orbit_sweep": sweep,
		"orbit_cast_actor": SERENA, "orbit_cast_times": [0.35, 0.75], "orbit_cast_index": 0,
	}))
	var endpoint := _clamp_arena(player + _flat_dir(orbit_end_a, player) * 8.0)
	steps.append(_step("telegraph", 0.55, "Órbita Espelhada — Corte", {
		"pose_a": "windup", "pose_b": "cast", "line_a_from": orbit_end_a,
		"line_a_to": endpoint, "line_width": 2.2, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.38, "Órbita Espelhada — Corte", {
		"pose_a": "lunge", "pose_b": "cast", "move_a": true, "to_a": endpoint,
		"damage": lunge_damage,
	}))
	steps.append(_recover(1.0))
	return steps


func _build_slam_runes() -> Array[Dictionary]:
	state_changed.emit("Queda e Runas")
	var staging := _staging_duo_styles()
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.62)]
	var player := _player_pos()
	var slam_center := _clamp_arena(player)
	var centers := _rune_centers(2)
	# Desloca as runas para não empilhar exatamente no centro do slam.
	centers[0] = _clamp_arena(player + Vector3(6.0, 0, 3.0))
	steps.append(_step("telegraph", 0.88, "Queda e Runas", {
		"pose_a": "leap", "pose_b": "cast", "circle_a": slam_center,
		"circle_b": centers[0], "circle_radius": 5.2,
		"color_a": AURELIA_SECONDARY, "color_b": SERENA_SECONDARY,
		"rune_centers": centers, "rune_radius": 3.4,
	}))
	steps.append(_step("leap_slam", 0.56, "Queda e Runas", {
		"pose_a": "leap", "pose_b": "cast", "move_a": true, "to_a": slam_center,
		"arc_height": 6.8, "slam_actor": AURELIA, "slam_center": slam_center,
		"slam_radius": 5.2, "keep_telegraphs": true,
		"color_a": AURELIA_SECONDARY, "color_b": SERENA_SECONDARY,
		"circle_b": centers[0], "circle_radius": 3.4,
	}))
	steps.append(_step("rune_explode", 0.40, "Queda e Runas", {
		"pose_a": "recover", "pose_b": "cast", "rune_centers": centers,
		"rune_radius": 3.4, "color_b": SERENA_SECONDARY,
	}))
	steps.append(_recover(1.05))
	return steps


# --- Transições e morte ------------------------------------------------------

func _enter_phase_two() -> void:
	if _phase >= 2 or _defeated:
		return
	_phase = 2
	_serena_entered = true
	_transitioning = true
	_attack_queue.clear()
	_clear_projectiles()
	_hide_telegraphs()
	_clear_player_root()
	for i in range(2):
		_actors[i].set_active(false)
		_actors[i].set_pose("bow" if _alive[i] else "defeated")
	phase_changed.emit(2)
	_emit_health()
	state_changed.emit("Serena entra na dança")
	var staging := _staging_duo_styles()
	_steps = [
		_step("move", 1.10, "Serena entra na dança", {
			"pose_a": "bow", "pose_b": "bow",
			"move_a": _alive[AURELIA], "move_b": true,
			"to_a": staging[AURELIA], "to_b": staging[SERENA], "arc_height": 2.2,
		}),
		_step("wait", 0.80, "Serena entra na dança", {"pose_a": "bow", "pose_b": "bow"}),
		_step("finish_transition", 0.05, "Dança a dois", {"pose_a": "idle", "pose_b": "cast"}),
	]
	_step_index = -1
	_step_timer = 0.0
	_step_started = false


func _mark_sister_defeated(idx: int) -> void:
	_actors[idx].set_active(false)
	_actors[idx].set_pose("defeated")


func _on_sister_death(idx: int) -> void:
	_mark_sister_defeated(idx)
	_attack_queue.clear()
	_clear_projectiles()
	_hide_telegraphs()
	_clear_effects()
	_clear_player_root()
	var fallen := "Aurelia" if idx == AURELIA else "Serena"
	var survivor := "Serena continua à distância" if idx == AURELIA else "Aurelia continua corpo a corpo"
	state_changed.emit("%s caiu — %s" % [fallen, survivor])
	_steps = [_step("wait", 1.10, "%s caiu" % fallen, {
		"pose_a": "recover" if _alive[AURELIA] else "defeated",
		"pose_b": "recover" if _alive[SERENA] else "defeated",
	})]
	_step_index = -1
	_step_timer = 0.0
	_step_started = false


func _enter_defeated() -> void:
	if _defeated:
		return
	_defeated = true
	_transitioning = false
	_steps.clear()
	_step_index = -1
	_clear_projectiles()
	_hide_telegraphs()
	_clear_effects()
	_clear_player_root()
	for actor in _actors:
		actor.set_active(false)
		actor.set_pose("defeated")
	state_changed.emit("Última Reverência")
	defeated.emit()


# --- Motor de passos ---------------------------------------------------------

func _begin_step(step: Dictionary) -> void:
	_attack_hit_done = false
	step["from_a"] = (_actors[0] as Node3D).global_position
	step["from_b"] = (_actors[1] as Node3D).global_position
	for i in range(2):
		var pose := str(step.get("pose_a" if i == 0 else "pose_b", "idle"))
		if not _alive[i]:
			pose = "defeated"
		elif _phase == 1 and i == SERENA:
			pose = "observe"
		_actors[i].set_pose(pose)
	var kind := str(step.get("kind", "wait"))
	if kind == "root_telegraph":
		# Captura a posição só quando o telegraph aparece: o jogador tem a
		# janela do círculo para sair, mas não escapa só por ter andado durante
		# o reposicionamento anterior das irmãs.
		var center := _clamp_arena(_player_pos())
		step["root_center"] = center
		if _step_index + 1 < _steps.size():
			_steps[_step_index + 1]["root_center"] = center
	if kind in ["telegraph", "rune_telegraph", "root_telegraph", "root_apply"]:
		_show_step_telegraphs(step)
	elif kind == "leap_slam" and bool(step.get("keep_telegraphs", false)):
		_show_step_telegraphs(step)
	elif kind == "root_hold":
		var player := _player_pos()
		var from_pos := (_actors[AURELIA] as Node3D).global_position
		var endpoint := _clamp_arena(player + _flat_dir(from_pos, player) * 8.0)
		step["root_lunge_from"] = from_pos
		step["root_lunge_to"] = endpoint
		# O próximo passo reutiliza a linha capturada aqui.
		if _step_index + 1 < _steps.size():
			_steps[_step_index + 1]["from_a"] = from_pos
			_steps[_step_index + 1]["to_a"] = endpoint
		_hide_telegraphs()
		_telegraphs[0].show_line(from_pos, endpoint, 2.35, AURELIA_ACCENT)
		_telegraphs[1].show_circle(player, 1.45, SERENA_ACCENT)
		if _player != null and _player.has_method("is_rooted") and _player.call("is_rooted"):
			state_changed.emit("PRESO! Shift/Espaço/WASD 3x para soltar")
		else:
			state_changed.emit("Prisão evitada — Aurelia avança")
	elif kind != "root_lunge":
		_hide_telegraphs()

	if kind == "throw":
		_throw_spell(step)
	elif kind == "root_apply":
		_apply_root_if_inside(step)
	elif kind == "finish_transition":
		_transitioning = false
		for i in range(2):
			_actors[i].set_active(_alive[i] and (i == AURELIA or _serena_entered))
		state_changed.emit("Dança a dois")


func _update_step(step: Dictionary, t: float, delta: float) -> void:
	var kind := str(step.get("kind", "wait"))
	var eased := t
	if kind in ["lunge", "root_lunge"]:
		eased = 1.0 - pow(1.0 - t, 3.0)
	elif kind in ["move", "orbit"]:
		eased = t * t * (3.0 - 2.0 * t)

	if kind == "orbit":
		var center: Vector3 = step.get("orbit_center", _player_pos())
		var sweep := float(step.get("orbit_sweep", 0.0)) * eased
		if bool(step.get("orbit_a", false)) and _alive[AURELIA]:
			_set_actor_pos(AURELIA, _orbit_point(center, float(step.get("orbit_radius_a", 13.0)), float(step.get("orbit_angle_a", 0.0)) + sweep))
		if bool(step.get("orbit_b", false)) and _alive[SERENA]:
			var pos := _orbit_point(center, float(step.get("orbit_radius_b", 19.0)), float(step.get("orbit_angle_b", 0.0)) + sweep)
			pos.y = 0.45
			_set_actor_pos(SERENA, pos)
		for i in range(2):
			if _alive[i]:
				_actors[i].face_toward(_player_pos(), delta, 12.0)
		_update_orbit_casts(step, t)
		return

	for idx in range(2):
		if not _alive[idx]:
			continue
		var is_root_lunge := kind == "root_lunge" and idx == AURELIA
		var move_key := "move_a" if idx == 0 else "move_b"
		if not is_root_lunge and not bool(step.get(move_key, false)):
			continue
		var from_pos: Vector3 = step.get("from_a" if idx == 0 else "from_b", (_actors[idx] as Node3D).global_position)
		var to_pos: Vector3 = step.get("to_a" if idx == 0 else "to_b", from_pos)
		var pos := from_pos.lerp(to_pos, eased)
		var arc := float(step.get("arc_height", 0.0))
		if arc > 0.0:
			pos.y = lerpf(from_pos.y, to_pos.y, eased) + sin(t * PI) * arc
		_set_actor_pos(idx, pos)
		_actors[idx].face_direction(to_pos - from_pos)

	if kind in ["lunge", "root_lunge"]:
		_check_lunge_hit(step)
	elif kind in ["wait", "telegraph", "throw", "rune_telegraph", "root_telegraph", "root_hold"]:
		_face_idle_actors(delta)


func _finish_step(step: Dictionary) -> void:
	var kind := str(step.get("kind", "wait"))
	if kind == "leap_slam":
		var actor_idx := int(step.get("slam_actor", 0))
		_actors[actor_idx].set_pose("slam")
		var center: Vector3 = step.get("slam_center", (_actors[actor_idx] as Node3D).global_position)
		var radius := float(step.get("slam_radius", 5.0))
		var color: Color = step.get("color_a" if actor_idx == 0 else "color_b", AURELIA_SECONDARY)
		_spawn_shockwave(center, radius, color)
		var player := _player_pos()
		if Vector2(player.x - center.x, player.z - center.z).length() <= radius and player.y < 1.25:
			_damage_player(slam_damage, center)
		_hide_telegraphs()
	elif kind == "rune_explode":
		_explode_runes(step)
	elif kind == "root_lunge":
		_clear_player_root()
		_hide_telegraphs()


func _apply_root_if_inside(step: Dictionary) -> void:
	var center: Vector3 = step.get("root_center", _player_pos())
	var radius := float(step.get("root_radius", 3.3))
	var player := _player_pos()
	if Vector2(player.x - center.x, player.z - center.z).length() <= radius and player.y < 2.2:
		if _player != null and _player.has_method("apply_root"):
			_player.call("apply_root", 1.8, 3)
		state_changed.emit("PRESO! Shift/Espaço/WASD 3x para soltar")
	else:
		state_changed.emit("Prisão de Runas evitada")


func _explode_runes(step: Dictionary) -> void:
	var centers: Array = step.get("rune_centers", [])
	var radius := float(step.get("rune_radius", 3.4))
	var color: Color = step.get("color_b", SERENA_SECONDARY)
	var player := _player_pos()
	var hit := false
	for center_value in centers:
		var center: Vector3 = center_value
		_spawn_shockwave(center, radius, color)
		if Vector2(player.x - center.x, player.z - center.z).length() <= radius and player.y < 1.3:
			hit = true
	if hit:
		_damage_player(rune_damage, (_actors[SERENA] as Node3D).global_position)
	_hide_telegraphs()


func _update_orbit_casts(step: Dictionary, t: float) -> void:
	if not step.has("orbit_cast_times"):
		return
	var times: Array = step["orbit_cast_times"]
	var index := int(step.get("orbit_cast_index", 0))
	while index < times.size() and t >= float(times[index]):
		_throw_spell({
			"throw_actor": int(step.get("orbit_cast_actor", SERENA)),
			"throw_target": _player_pos() + Vector3.UP * 1.15,
			"throw_color": SERENA_ACCENT,
			"throw_speed": spell_speed,
			"throw_damage": spell_damage,
			"throw_scale": 1.35,
			"throw_spin": 9.0,
		})
		index += 1
	step["orbit_cast_index"] = index


func _check_lunge_hit(step: Dictionary) -> void:
	if _attack_hit_done or _player == null or not _alive[AURELIA]:
		return
	var player := _player_pos()
	if player.y > 2.35:
		return
	var from_pos: Vector3 = step.get("from_a", Vector3.ZERO)
	var to_pos: Vector3 = step.get("to_a", Vector3.ZERO)
	if _point_segment_distance_xz(player, from_pos, to_pos) <= 1.65:
		_attack_hit_done = true
		_contact_cooldowns[AURELIA] = 0.85
		_damage_player(float(step.get("damage", lunge_damage)), (_actors[AURELIA] as Node3D).global_position)
		if str(step.get("kind", "")) == "root_lunge":
			_clear_player_root()


func _throw_spell(step: Dictionary) -> void:
	var actor_idx := int(step.get("throw_actor", SERENA))
	if not _alive[actor_idx]:
		return
	var actor: Node3D = _actors[actor_idx]
	var target: Vector3 = step.get("throw_target", _player_pos() + Vector3.UP * 1.15)
	var spawn := actor.global_position + Vector3.UP * 2.25 + _flat_dir(actor.global_position, target) * 0.8
	var projectile = NeedleProjectile.new()
	var parent := get_parent()
	if parent == null:
		parent = self
	projectile.setup(
		spawn, target,
		float(step.get("throw_speed", spell_speed)),
		float(step.get("throw_damage", spell_damage)),
		step.get("throw_color", SERENA_ACCENT),
		float(step.get("throw_scale", 1.35)),
		float(step.get("throw_spin", 9.0))
	)
	parent.add_child(projectile)


func _spawn_shockwave(center: Vector3, radius: float, color: Color) -> void:
	var telegraph = Telegraph.new()
	add_child(telegraph)
	telegraph.show_ring(center, 0.5, color)
	_effects.append({
		"node": telegraph, "age": 0.0, "duration": 0.55,
		"center": center, "max_radius": radius + 1.6, "color": color,
	})


func _update_effects(delta: float) -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		var age := float(effect.get("age", 0.0)) + delta
		effect["age"] = age
		var duration := maxf(0.01, float(effect.get("duration", 0.55)))
		var node = effect.get("node")
		if age >= duration or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				node.queue_free()
			_effects.remove_at(i)
			continue
		var t := age / duration
		var radius := lerpf(0.5, float(effect.get("max_radius", 6.0)), 1.0 - pow(1.0 - t, 2.0))
		node.show_ring(effect.get("center", Vector3.ZERO), radius, effect.get("color", Color.WHITE))
		_effects[i] = effect


func _show_step_telegraphs(step: Dictionary) -> void:
	_hide_telegraphs()
	var width := float(step.get("line_width", 2.2))
	var radius := float(step.get("circle_radius", 5.0))
	var used := 0
	if step.has("line_a_from") and step.has("line_a_to") and _alive[AURELIA]:
		_telegraphs[used].show_line(step["line_a_from"], step["line_a_to"], width, step.get("color_a", AURELIA_ACCENT))
		used += 1
	elif step.has("circle_a") and _alive[AURELIA]:
		_telegraphs[used].show_circle(step["circle_a"], radius, step.get("color_a", AURELIA_SECONDARY))
		used += 1
	if step.has("root_center"):
		_telegraphs[used].show_circle(step["root_center"], float(step.get("root_radius", 3.3)), step.get("color_b", SERENA_ACCENT))
		used += 1
	elif step.has("rune_centers"):
		for center in step["rune_centers"]:
			if used >= _telegraphs.size():
				break
			_telegraphs[used].show_circle(center, float(step.get("rune_radius", 3.4)), step.get("color_b", SERENA_SECONDARY))
			used += 1
	elif step.has("line_b_from") and step.has("line_b_to") and _alive[SERENA]:
		_telegraphs[used].show_line(step["line_b_from"], step["line_b_to"], width, step.get("color_b", SERENA_ACCENT))
		used += 1
	elif step.has("circle_b") and _alive[SERENA]:
		_telegraphs[used].show_circle(step["circle_b"], radius, step.get("color_b", SERENA_SECONDARY))
		used += 1


func _hide_telegraphs() -> void:
	for telegraph in _telegraphs:
		if telegraph != null and is_instance_valid(telegraph):
			telegraph.hide_all()


func _clear_effects() -> void:
	for effect in _effects:
		var node = effect.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	_effects.clear()


func _clear_projectiles() -> void:
	if not is_inside_tree():
		return
	for projectile in get_tree().get_nodes_in_group("boss_projectile"):
		if is_instance_valid(projectile):
			projectile.queue_free()


func _clear_player_root() -> void:
	if _player != null and is_instance_valid(_player) and _player.has_method("clear_root"):
		_player.call("clear_root")


func _damage_player(amount: float, source_pos: Vector3) -> void:
	if _player != null and is_instance_valid(_player) and _player.has_method("take_damage"):
		_player.take_damage(amount, source_pos)


func _face_idle_actors(delta: float) -> void:
	if _actors.size() != 2:
		return
	var kind := str(_current_step().get("kind", ""))
	if kind in ["lunge", "root_lunge", "orbit"]:
		return
	for idx in range(2):
		if not _alive[idx]:
			continue
		var actor: Node3D = _actors[idx]
		if _phase == 1 and idx == SERENA:
			actor.global_position.y = 5.0 + sin(_time * 1.6) * 0.28
		elif idx == SERENA and _serena_entered and kind not in ["move", "leap_slam"]:
			actor.global_position.y = move_toward(actor.global_position.y, 0.45 + sin(_time * 2.0) * 0.08, delta * 3.0)
		actor.face_toward(_player_pos(), delta, 7.0)


func _set_actor_pos(idx: int, pos: Vector3) -> void:
	(_actors[idx] as Node3D).global_position = _clamp_arena(pos, true)


func _reposition_actor(idx: int, distance: float, duration: float) -> Dictionary:
	var opts := {
		"pose_a": "idle" if _alive[AURELIA] else "defeated",
		"pose_b": ("observe" if _phase == 1 else "cast") if _alive[SERENA] else "defeated",
		"arc_height": 0.7,
	}
	if idx == AURELIA:
		opts["move_a"] = true
		opts["to_a"] = _staging_actor(AURELIA, distance)
	else:
		opts["move_b"] = true
		opts["to_b"] = _staging_actor(SERENA, distance)
	return _step("move", duration, "Reposicionando", opts)


func _reposition_duo(staging: Array, duration: float) -> Dictionary:
	return _step("move", duration, "Reposicionando", {
		"pose_a": "idle", "pose_b": "cast",
		"move_a": _alive[AURELIA], "move_b": _alive[SERENA],
		"to_a": staging[AURELIA], "to_b": staging[SERENA], "arc_height": 0.7,
	})


func _recover(duration: float) -> Dictionary:
	var solo_factor := 0.82 if _phase == 2 and not (_alive[AURELIA] and _alive[SERENA]) else 1.0
	return _step("wait", duration * solo_factor, "Recuperação", {
		"pose_a": "recover" if _alive[AURELIA] else "defeated",
		"pose_b": ("observe" if _phase == 1 else "recover") if _alive[SERENA] else "defeated",
	})


func _staging_actor(idx: int, distance: float) -> Vector3:
	var player := _player_pos()
	var actor_pos := (_actors[idx] as Node3D).global_position
	var dir := _flat_dir(player, actor_pos)
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, -1.0)
	var side := _perp(dir)
	var side_offset := 3.0 if idx == AURELIA else -4.0
	var pos := _clamp_arena(player + dir * distance + side * side_offset)
	pos.y = 0.45 if idx == SERENA and _serena_entered else 0.0
	return pos


func _staging_duo_styles() -> Array:
	var player := _player_pos()
	var midpoint := ((_actors[0] as Node3D).global_position + (_actors[1] as Node3D).global_position) * 0.5
	var forward := _flat_dir(player, midpoint)
	if forward.length_squared() < 0.001:
		forward = Vector3(0.0, 0.0, -1.0)
	var side := _perp(forward)
	var aurelia_pos := _clamp_arena(player + forward * 7.0 - side * 13.0)
	var serena_pos := _clamp_arena(player + forward * 8.0 + side * 19.0)
	serena_pos.y = 0.45
	return [aurelia_pos, serena_pos]


func _step(kind: String, duration: float, label: String, opts: Dictionary = {}) -> Dictionary:
	var step := {"kind": kind, "duration": duration, "label": label}
	for key in opts.keys():
		step[key] = opts[key]
	return step


func _orbit_point(center: Vector3, radius: float, angle: float) -> Vector3:
	return _clamp_arena(center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))


func _flat_dir(from_pos: Vector3, to_pos: Vector3) -> Vector3:
	var dir := Vector3(to_pos.x - from_pos.x, 0.0, to_pos.z - from_pos.z)
	return dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD


func _perp(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x).normalized()


func _clamp_arena(pos: Vector3, keep_y: bool = false) -> Vector3:
	return Vector3(
		clampf(pos.x, -arena_bounds, arena_bounds),
		pos.y if keep_y else 0.0,
		clampf(pos.z, -arena_bounds, arena_bounds)
	)


func _point_segment_distance_xz(point: Vector3, a: Vector3, b: Vector3) -> float:
	var p := Vector2(point.x, point.z)
	var start := Vector2(a.x, a.z)
	var end := Vector2(b.x, b.z)
	var segment := end - start
	var length_sq := segment.length_squared()
	if length_sq < 0.0001:
		return p.distance_to(start)
	var t := clampf((p - start).dot(segment) / length_sq, 0.0, 1.0)
	return p.distance_to(start + segment * t)
