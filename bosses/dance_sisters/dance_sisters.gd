extends Node3D
class_name DanceSisters
## Aurelia & Serena — Irmãs da Dança.
##
## Boss original inspirado em duelos sincronizados: na fase 1 Aurelia luta
## sozinha enquanto Serena observa; aos 58% de HP, Serena entra e os ataques
## passam a funcionar como coreografia em compassos, com telegraphs, pausas de
## leitura e janelas de recuperação.

signal health_changed(current_hp: float, max_hp: float)
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

const SisterActor := preload("res://bosses/dance_sisters/dance_sister_actor.gd")
const NeedleProjectile := preload("res://bosses/dance_sisters/needle_projectile.gd")
const Telegraph := preload("res://bosses/dance_sisters/dance_telegraph.gd")

const AURELIA_ACCENT := Color(0.16, 0.92, 0.74)
const AURELIA_SECONDARY := Color(0.98, 0.76, 0.30)
const SERENA_ACCENT := Color(1.0, 0.38, 0.66)
const SERENA_SECONDARY := Color(0.72, 0.58, 1.0)

@export_group("Combat")
@export var max_hp: float = 2200.0
@export var phase2_hp_threshold: float = 0.58
@export var contact_damage: float = 12.0
@export var lunge_damage: float = 18.0
@export var needle_damage: float = 10.0
@export var needle_speed: float = 30.0
@export var slam_damage: float = 24.0
@export var arena_bounds: float = 56.0

var current_hp: float = 2200.0

var _phase: int = 1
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
	current_hp = max_hp
	_build_actors()
	_build_telegraphs()
	_find_player()
	reset_boss()


func reset_boss() -> void:
	_phase = 1
	_defeated = false
	_transitioning = false
	current_hp = max_hp
	_attack_queue.clear()
	_last_attack = ""
	_contact_cooldowns = [0.0, 0.0]
	_clear_projectiles()
	_hide_telegraphs()
	_clear_effects()

	if _actors.size() == 2:
		var aurelia: Node3D = _actors[0]
		var serena: Node3D = _actors[1]
		aurelia.global_position = Vector3(-4.0, 0.0, -18.0)
		aurelia.rotation = Vector3(0.0, 0.25, 0.0)
		aurelia.set_pose("bow")
		aurelia.set_active(true)
		serena.global_position = Vector3(11.0, 5.0, -33.0)
		serena.rotation = Vector3(0.0, -0.35, 0.0)
		serena.set_pose("observe")
		serena.set_active(false)

	_steps = [
		_step("wait", 0.85, "Reverência Inicial", {"pose_a": "bow", "pose_b": "observe"}),
	]
	_step_index = -1
	_step_timer = 0.0
	_step_started = false
	phase_changed.emit(_phase)
	health_changed.emit(current_hp, max_hp)
	state_changed.emit("Reverência Inicial")


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, hit_segment: Node3D = null) -> void:
	if _defeated or amount <= 0.0:
		return
	if hit_segment != null and hit_segment.has_method("get_pose"):
		# A hurtbox inativa já impede o acerto; esta checagem protege chamadas
		# diretas e mantém Serena inalcançável enquanto observa.
		if hit_segment.get("is_active") == false:
			return
	if _transitioning and amount < current_hp:
		return

	current_hp = maxf(0.0, current_hp - amount)
	if hit_segment != null and hit_segment.has_method("flash_hit"):
		hit_segment.flash_hit()
	health_changed.emit(current_hp, max_hp)

	if current_hp <= 0.0:
		_enter_defeated()
	elif _phase == 1 and current_hp <= max_hp * phase2_hp_threshold:
		_enter_phase_two()


func on_sister_contact(actor: Node3D, body: Node3D) -> void:
	if _defeated or _transitioning or body == null:
		return
	var idx := _actors.find(actor)
	if idx < 0 or _contact_cooldowns[idx] > 0.0:
		return
	var step := _current_step()
	if not step.is_empty() and str(step.get("kind", "")) == "lunge" and _attack_hit_done:
		return
	_contact_cooldowns[idx] = 0.85
	_damage_player(contact_damage, actor.global_position)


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
	for i in range(2):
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
	if _transitioning or _defeated:
		return
	if _attack_queue.is_empty():
		var attacks: Array[String] = []
		if _phase == 1:
			attacks = ["lunge", "needle", "waltz_steps", "slam"]
		else:
			attacks = ["cross_lunge", "call_response", "orbit_cut", "needle_duet", "double_slam"]
		attacks.shuffle()
		if attacks.size() > 1 and attacks[0] == _last_attack:
			var first := attacks[0]
			attacks[0] = attacks[1]
			attacks[1] = first
		_attack_queue = attacks
	var attack: String = str(_attack_queue.pop_front())
	_last_attack = attack
	_steps = _build_attack(attack)


func _build_attack(attack: String) -> Array[Dictionary]:
	match attack:
		"lunge":
			return _build_lunge()
		"needle":
			return _build_needle_solo()
		"waltz_steps":
			return _build_waltz_steps()
		"slam":
			return _build_slam_solo()
		"cross_lunge":
			return _build_cross_lunge()
		"call_response":
			return _build_call_response()
		"orbit_cut":
			return _build_orbit_cut()
		"needle_duet":
			return _build_needle_duet()
		"double_slam":
			return _build_double_slam()
	return _build_lunge()


func _build_lunge() -> Array[Dictionary]:
	state_changed.emit("Passo Cortante")
	var steps: Array[Dictionary] = [_reposition_solo(17.0, 0.62)]
	var player := _player_pos()
	var start := _staging_solo(17.0)
	var dir := _flat_dir(start, player)
	var endpoint := _clamp_arena(player + dir * 9.0)
	steps.append(_step("telegraph", 0.78, "Passo Cortante", {
		"pose_a": "windup", "line_a_from": start, "line_a_to": endpoint,
		"line_width": 2.35, "color_a": AURELIA_ACCENT,
	}))
	steps.append(_step("lunge", 0.38, "Passo Cortante", {
		"pose_a": "lunge", "move_a": true, "to_a": endpoint, "damage": lunge_damage,
	}))
	steps.append(_recover(0.95))
	return steps


func _build_needle_solo() -> Array[Dictionary]:
	state_changed.emit("Agulhas em Compassos")
	var steps: Array[Dictionary] = [_reposition_solo(19.0, 0.58)]
	var player := _player_pos()
	var start := _staging_solo(19.0)
	var side := _perp(_flat_dir(start, player))
	steps.append(_step("telegraph", 0.62, "Agulhas em Compassos", {
		"pose_a": "throw", "line_a_from": start, "line_a_to": player,
		"line_width": 0.55, "color_a": AURELIA_ACCENT,
	}))
	for offset in [-2.2, 0.0, 2.2]:
		steps.append(_step("throw", 0.20, "Agulhas em Compassos", {
			"pose_a": "throw", "throw_actor": 0,
			"throw_target": player + side * offset + Vector3.UP * 1.15,
			"throw_color": AURELIA_ACCENT,
		}))
	steps.append(_recover(0.85))
	return steps


func _build_waltz_steps() -> Array[Dictionary]:
	state_changed.emit("Valsa de Três Passos")
	var steps: Array[Dictionary] = [_reposition_solo(14.0, 0.55)]
	var player := _player_pos()
	var previous := _staging_solo(14.0)
	var dir := _flat_dir(previous, player)
	var side := _perp(dir)
	var targets := [
		player + side * -3.4,
		player + side * 3.8,
		player,
	]
	for i in range(targets.size()):
		var target: Vector3 = targets[i]
		var step_dir := _flat_dir(previous, target)
		var endpoint := _clamp_arena(target + step_dir * 7.0)
		steps.append(_step("telegraph", 0.42, "Valsa de Três Passos", {
			"pose_a": "windup", "line_a_from": previous, "line_a_to": endpoint,
			"line_width": 2.0, "color_a": AURELIA_ACCENT,
		}))
		steps.append(_step("lunge", 0.30, "Valsa de Três Passos", {
			"pose_a": "lunge", "move_a": true, "to_a": endpoint, "damage": lunge_damage - 2.0,
		}))
		steps.append(_step("wait", 0.14, "Valsa de Três Passos", {"pose_a": "idle"}))
		previous = endpoint
	steps.append(_recover(0.95))
	return steps


func _build_slam_solo() -> Array[Dictionary]:
	state_changed.emit("Queda da Reverência")
	var steps: Array[Dictionary] = [_reposition_solo(15.0, 0.55)]
	var center := _clamp_arena(_player_pos())
	steps.append(_step("telegraph", 0.85, "Queda da Reverência", {
		"pose_a": "leap", "circle_a": center, "circle_radius": 5.6, "color_a": AURELIA_SECONDARY,
	}))
	steps.append(_step("leap_slam", 0.58, "Queda da Reverência", {
		"pose_a": "leap", "move_a": true, "to_a": center, "arc_height": 7.0,
		"slam_actor": 0, "slam_center": center, "slam_radius": 5.6,
		"keep_telegraphs": true, "color_a": AURELIA_SECONDARY,
	}))
	steps.append(_recover(1.15))
	return steps


func _build_cross_lunge() -> Array[Dictionary]:
	state_changed.emit("Cruzamento em X")
	var staging := _staging_duo(16.0)
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.68)]
	var player := _player_pos()
	var end_a := _clamp_arena(staging[1] + _flat_dir(staging[0], staging[1]) * 5.0)
	var end_b := _clamp_arena(staging[0] + _flat_dir(staging[1], staging[0]) * 5.0)
	steps.append(_step("telegraph", 0.82, "Cruzamento em X", {
		"pose_a": "windup", "pose_b": "windup",
		"line_a_from": staging[0], "line_a_to": end_a, "color_a": AURELIA_ACCENT,
		"line_b_from": staging[1], "line_b_to": end_b, "color_b": SERENA_ACCENT,
		"line_width": 2.25,
	}))
	steps.append(_step("lunge", 0.46, "Cruzamento em X", {
		"pose_a": "lunge", "pose_b": "lunge", "move_a": true, "move_b": true,
		"to_a": end_a, "to_b": end_b, "damage": lunge_damage,
	}))
	steps.append(_recover(1.0))
	return steps


func _build_call_response() -> Array[Dictionary]:
	state_changed.emit("Chamada e Resposta")
	var staging := _staging_duo(14.5)
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.60)]
	var player := _player_pos()
	var positions := [staging[0], staging[1]]
	var side := _perp(_flat_dir(staging[0], staging[1]))
	for beat in range(4):
		var actor_idx := beat % 2
		var offset := side * (2.6 if beat == 1 else (-2.6 if beat == 2 else 0.0))
		var target := player + offset
		var endpoint := _clamp_arena(target + _flat_dir(positions[actor_idx], target) * 8.0)
		var opts := {
			"pose_a": "windup" if actor_idx == 0 else "idle",
			"pose_b": "windup" if actor_idx == 1 else "idle",
			"line_width": 2.05,
		}
		if actor_idx == 0:
			opts["line_a_from"] = positions[0]
			opts["line_a_to"] = endpoint
			opts["color_a"] = AURELIA_ACCENT
		else:
			opts["line_b_from"] = positions[1]
			opts["line_b_to"] = endpoint
			opts["color_b"] = SERENA_ACCENT
		steps.append(_step("telegraph", 0.42, "Chamada e Resposta", opts))
		var lunge_opts := {
			"pose_a": "lunge" if actor_idx == 0 else "idle",
			"pose_b": "lunge" if actor_idx == 1 else "idle",
			"damage": lunge_damage - 1.0,
		}
		if actor_idx == 0:
			lunge_opts["move_a"] = true
			lunge_opts["to_a"] = endpoint
		else:
			lunge_opts["move_b"] = true
			lunge_opts["to_b"] = endpoint
		steps.append(_step("lunge", 0.30, "Chamada e Resposta", lunge_opts))
		steps.append(_step("wait", 0.16, "Chamada e Resposta", {"pose_a": "idle", "pose_b": "idle"}))
		positions[actor_idx] = endpoint
	steps.append(_recover(0.95))
	return steps


func _build_orbit_cut() -> Array[Dictionary]:
	state_changed.emit("Órbita Espelhada")
	var player := _player_pos()
	var staging := _staging_duo(13.0)
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.58)]
	var angle_a := atan2(staging[0].z - player.z, staging[0].x - player.x)
	var angle_b := atan2(staging[1].z - player.z, staging[1].x - player.x)
	var sweep := 2.35
	var orbit_end_a := _orbit_point(player, 13.0, angle_a + sweep)
	var orbit_end_b := _orbit_point(player, 13.0, angle_b + sweep)
	steps.append(_step("orbit", 1.55, "Órbita Espelhada", {
		"pose_a": "spin", "pose_b": "spin", "move_a": true, "move_b": true,
		"orbit_center": player, "orbit_radius": 13.0,
		"orbit_angle_a": angle_a, "orbit_angle_b": angle_b, "orbit_sweep": sweep,
		"to_a": orbit_end_a, "to_b": orbit_end_b,
	}))
	var end_a := _clamp_arena(orbit_end_b + _flat_dir(orbit_end_a, orbit_end_b) * 4.0)
	var end_b := _clamp_arena(orbit_end_a + _flat_dir(orbit_end_b, orbit_end_a) * 4.0)
	steps.append(_step("telegraph", 0.55, "Órbita Espelhada", {
		"pose_a": "windup", "pose_b": "windup",
		"line_a_from": orbit_end_a, "line_a_to": end_a, "color_a": AURELIA_ACCENT,
		"line_b_from": orbit_end_b, "line_b_to": end_b, "color_b": SERENA_ACCENT,
		"line_width": 2.15,
	}))
	steps.append(_step("lunge", 0.42, "Órbita Espelhada", {
		"pose_a": "lunge", "pose_b": "lunge", "move_a": true, "move_b": true,
		"to_a": end_a, "to_b": end_b, "damage": lunge_damage,
	}))
	steps.append(_recover(1.0))
	return steps


func _build_needle_duet() -> Array[Dictionary]:
	state_changed.emit("Dueto de Agulhas")
	var staging := _staging_duo(19.0)
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.58)]
	var player := _player_pos()
	steps.append(_step("telegraph", 0.58, "Dueto de Agulhas", {
		"pose_a": "throw", "pose_b": "throw",
		"line_a_from": staging[0], "line_a_to": player, "color_a": AURELIA_ACCENT,
		"line_b_from": staging[1], "line_b_to": player, "color_b": SERENA_ACCENT,
		"line_width": 0.5,
	}))
	var side := _perp(_flat_dir(staging[0], player))
	for beat in range(4):
		var actor_idx := beat % 2
		var offset := side * (-1.8 if beat < 2 else 1.8)
		steps.append(_step("throw", 0.20, "Dueto de Agulhas", {
			"pose_a": "throw" if actor_idx == 0 else "idle",
			"pose_b": "throw" if actor_idx == 1 else "idle",
			"throw_actor": actor_idx,
			"throw_target": player + offset + Vector3.UP * 1.15,
			"throw_color": AURELIA_ACCENT if actor_idx == 0 else SERENA_ACCENT,
		}))
	steps.append(_recover(0.9))
	return steps


func _build_double_slam() -> Array[Dictionary]:
	state_changed.emit("Reverência Dupla")
	var staging := _staging_duo(15.0)
	var steps: Array[Dictionary] = [_reposition_duo(staging, 0.60)]
	var player := _player_pos()
	var side := _perp(_flat_dir(staging[0], staging[1]))
	var center_a := _clamp_arena(player + side * -3.1)
	var center_b := _clamp_arena(player + side * 3.1)
	steps.append(_step("telegraph", 0.82, "Reverência Dupla", {
		"pose_a": "leap", "pose_b": "leap",
		"circle_a": center_a, "circle_b": center_b, "circle_radius": 5.0,
		"color_a": AURELIA_SECONDARY, "color_b": SERENA_SECONDARY,
	}))
	steps.append(_step("leap_slam", 0.55, "Reverência Dupla", {
		"pose_a": "leap", "pose_b": "leap", "move_a": true, "to_a": center_a,
		"arc_height": 6.6, "slam_actor": 0, "slam_center": center_a, "slam_radius": 5.0,
		"keep_telegraphs": true, "color_a": AURELIA_SECONDARY, "color_b": SERENA_SECONDARY,
		"circle_b": center_b, "circle_radius": 5.0,
	}))
	steps.append(_step("leap_slam", 0.55, "Reverência Dupla", {
		"pose_a": "recover", "pose_b": "leap", "move_b": true, "to_b": center_b,
		"arc_height": 6.6, "slam_actor": 1, "slam_center": center_b, "slam_radius": 5.0,
		"keep_telegraphs": true, "color_b": SERENA_SECONDARY,
		"circle_b": center_b, "circle_radius": 5.0,
	}))
	steps.append(_recover(1.1))
	return steps


func _enter_phase_two() -> void:
	_phase = 2
	_transitioning = true
	_attack_queue.clear()
	_clear_projectiles()
	_hide_telegraphs()
	for actor in _actors:
		actor.set_active(false)
		actor.set_pose("bow")
	phase_changed.emit(2)
	state_changed.emit("Sincronização das Irmãs")
	var staging := _staging_duo(16.0)
	_steps = [
		_step("move", 1.15, "Sincronização das Irmãs", {
			"pose_a": "bow", "pose_b": "bow", "move_a": true, "move_b": true,
			"to_a": staging[0], "to_b": staging[1], "arc_height": 2.2,
		}),
		_step("wait", 0.85, "Sincronização das Irmãs", {"pose_a": "bow", "pose_b": "bow"}),
		_step("finish_transition", 0.05, "Dança Sincronizada", {"pose_a": "idle", "pose_b": "idle"}),
	]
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
	for actor in _actors:
		actor.set_active(false)
		actor.set_pose("defeated")
	state_changed.emit("Última Reverência")
	defeated.emit()


func _begin_step(step: Dictionary) -> void:
	_attack_hit_done = false
	step["from_a"] = (_actors[0] as Node3D).global_position
	step["from_b"] = (_actors[1] as Node3D).global_position
	(_actors[0] as Node).call("set_pose", str(step.get("pose_a", "idle")))
	(_actors[1] as Node).call("set_pose", str(step.get("pose_b", "observe" if _phase == 1 else "idle")))

	var kind := str(step.get("kind", "wait"))
	if kind == "telegraph":
		_show_step_telegraphs(step)
	elif kind == "leap_slam" and bool(step.get("keep_telegraphs", false)):
		_show_step_telegraphs(step)
	elif kind != "telegraph":
		_hide_telegraphs()

	if kind == "throw":
		_throw_needle(step)
	elif kind == "finish_transition":
		_transitioning = false
		for actor in _actors:
			actor.set_active(true)
		state_changed.emit("Dança Sincronizada")


func _update_step(step: Dictionary, t: float, delta: float) -> void:
	var kind := str(step.get("kind", "wait"))
	var eased := t
	if kind == "lunge":
		eased = 1.0 - pow(1.0 - t, 3.0)
	elif kind == "move" or kind == "orbit":
		eased = t * t * (3.0 - 2.0 * t)

	if kind == "orbit":
		var center: Vector3 = step.get("orbit_center", _player_pos())
		var radius := float(step.get("orbit_radius", 13.0))
		var sweep := float(step.get("orbit_sweep", 0.0)) * eased
		_set_actor_pos(0, _orbit_point(center, radius, float(step.get("orbit_angle_a", 0.0)) + sweep))
		_set_actor_pos(1, _orbit_point(center, radius, float(step.get("orbit_angle_b", 0.0)) + sweep))
		(_actors[0] as Node).call("face_toward", _player_pos(), delta, 12.0)
		(_actors[1] as Node).call("face_toward", _player_pos(), delta, 12.0)
		return

	for idx in range(2):
		var move_key := "move_a" if idx == 0 else "move_b"
		if not bool(step.get(move_key, false)):
			continue
		var from_pos: Vector3 = step.get("from_a" if idx == 0 else "from_b", (_actors[idx] as Node3D).global_position)
		var to_pos: Vector3 = step.get("to_a" if idx == 0 else "to_b", from_pos)
		var pos := from_pos.lerp(to_pos, eased)
		var arc := float(step.get("arc_height", 0.0))
		if arc > 0.0:
			pos.y = lerpf(from_pos.y, to_pos.y, eased) + sin(t * PI) * arc
		_set_actor_pos(idx, pos)
		(_actors[idx] as Node).call("face_direction", to_pos - from_pos)

	if kind == "lunge":
		_check_lunge_hit(step)
	elif kind == "wait" or kind == "telegraph" or kind == "throw":
		_face_idle_actors(delta)


func _finish_step(step: Dictionary) -> void:
	var kind := str(step.get("kind", "wait"))
	if kind == "leap_slam":
		var actor_idx := int(step.get("slam_actor", 0))
		(_actors[actor_idx] as Node).call("set_pose", "slam")
		var center: Vector3 = step.get("slam_center", (_actors[actor_idx] as Node3D).global_position)
		var radius := float(step.get("slam_radius", 5.0))
		var color: Color = step.get("color_a" if actor_idx == 0 else "color_b", AURELIA_SECONDARY)
		_spawn_shockwave(center, radius, color)
		var player := _player_pos()
		var flat_dist := Vector2(player.x - center.x, player.z - center.z).length()
		if flat_dist <= radius and player.y < 1.25:
			_damage_player(slam_damage, center)
		_hide_telegraphs()
	elif kind == "telegraph":
		# Mantém o desenho até o próximo passo começar; o execute esconde no início.
		pass


func _check_lunge_hit(step: Dictionary) -> void:
	if _attack_hit_done or _player == null:
		return
	var player := _player_pos()
	if player.y > 2.35:
		return
	for idx in range(2):
		if not bool(step.get("move_a" if idx == 0 else "move_b", false)):
			continue
		var from_pos: Vector3 = step.get("from_a" if idx == 0 else "from_b", Vector3.ZERO)
		var to_pos: Vector3 = step.get("to_a" if idx == 0 else "to_b", Vector3.ZERO)
		if _point_segment_distance_xz(player, from_pos, to_pos) <= 1.65:
			_attack_hit_done = true
			_contact_cooldowns[idx] = 0.85
			_damage_player(float(step.get("damage", lunge_damage)), (_actors[idx] as Node3D).global_position)
			return


func _throw_needle(step: Dictionary) -> void:
	var actor_idx := int(step.get("throw_actor", 0))
	var actor: Node3D = _actors[actor_idx]
	var target: Vector3 = step.get("throw_target", _player_pos() + Vector3.UP * 1.15)
	var spawn := actor.global_position + Vector3.UP * 2.25 + _flat_dir(actor.global_position, target) * 0.8
	var projectile = NeedleProjectile.new()
	var parent := get_parent()
	if parent == null:
		parent = self
	projectile.setup(spawn, target, needle_speed, needle_damage, step.get("throw_color", AURELIA_ACCENT))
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
	if step.has("line_a_from") and step.has("line_a_to"):
		_telegraphs[0].show_line(step["line_a_from"], step["line_a_to"], width, step.get("color_a", AURELIA_ACCENT))
	elif step.has("circle_a"):
		_telegraphs[0].show_circle(step["circle_a"], radius, step.get("color_a", AURELIA_SECONDARY))
	if step.has("line_b_from") and step.has("line_b_to"):
		_telegraphs[1].show_line(step["line_b_from"], step["line_b_to"], width, step.get("color_b", SERENA_ACCENT))
	elif step.has("circle_b"):
		_telegraphs[1].show_circle(step["circle_b"], radius, step.get("color_b", SERENA_SECONDARY))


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


func _damage_player(amount: float, source_pos: Vector3) -> void:
	if _player != null and is_instance_valid(_player) and _player.has_method("take_damage"):
		_player.take_damage(amount, source_pos)


func _face_idle_actors(delta: float) -> void:
	if _actors.size() != 2:
		return
	var step := _current_step()
	var kind := str(step.get("kind", ""))
	if kind == "lunge" or kind == "orbit":
		return
	for idx in range(2):
		var actor: Node3D = _actors[idx]
		if _phase == 1 and idx == 1:
			actor.global_position.y = 5.0 + sin(_time * 1.6) * 0.28
		actor.call("face_toward", _player_pos(), delta, 7.0)


func _set_actor_pos(idx: int, pos: Vector3) -> void:
	var actor: Node3D = _actors[idx]
	actor.global_position = _clamp_arena(pos, true)


func _reposition_solo(distance: float, duration: float) -> Dictionary:
	return _step("move", duration, "Reposicionando", {
		"pose_a": "idle", "pose_b": "observe", "move_a": true,
		"to_a": _staging_solo(distance), "arc_height": 0.7,
	})


func _reposition_duo(staging: Array, duration: float) -> Dictionary:
	return _step("move", duration, "Reposicionando", {
		"pose_a": "idle", "pose_b": "idle", "move_a": true, "move_b": true,
		"to_a": staging[0], "to_b": staging[1], "arc_height": 0.7,
	})


func _recover(duration: float) -> Dictionary:
	return _step("wait", duration, "Recuperação", {
		"pose_a": "recover",
		"pose_b": "observe" if _phase == 1 else "recover",
	})


func _staging_solo(distance: float) -> Vector3:
	var player := _player_pos()
	var actor_pos := (_actors[0] as Node3D).global_position
	var dir := _flat_dir(player, actor_pos)
	if dir.length_squared() < 0.001:
		dir = Vector3(0.0, 0.0, -1.0)
	var side := _perp(dir)
	return _clamp_arena(player + dir * distance + side * 3.0)


func _staging_duo(distance: float) -> Array:
	var player := _player_pos()
	var midpoint := ((_actors[0] as Node3D).global_position + (_actors[1] as Node3D).global_position) * 0.5
	var forward := _flat_dir(player, midpoint)
	if forward.length_squared() < 0.001:
		forward = Vector3(0.0, 0.0, -1.0)
	var side := _perp(forward)
	var center := player + forward * (distance * 0.45)
	return [
		_clamp_arena(center + side * -distance),
		_clamp_arena(center + side * distance),
	]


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
