extends Node3D
class_name SlimeKing
## Rei Geleia — boss simples da Floresta 1, inspirado no King Slime.
##
## Alvo grande e fácil de acertar para novos jogadores: saltos telegrafados
## perseguindo o jogador, salto alto com slam e geleinhas invocadas. Abaixo
## de 38% de HP entra na fase final: um pouco menor, mais rápido e com
## sequência curta de saltos, sem virar injusto.
##
## Visual em slime_king_visual.gd, minions em slime_minion.gd e telegraphs
## em slime_telegraph.gd; aqui fica só a máquina de estados e o contrato.

signal health_changed(current_hp: float, max_hp: float)
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

const VisualScript := preload("res://bosses/slime_king/slime_king_visual.gd")
const MinionScript := preload("res://bosses/slime_king/slime_minion.gd")
const TelegraphScript := preload("res://bosses/slime_king/slime_telegraph.gd")

enum State { IDLE, HOP_WINDUP, HOP_AIR, LAND_RECOVER, SLAM_WINDUP, SLAM_AIR, SUMMON, PHASE_TRANSITION, DEFEATED }

@export var base_max_hp: float = 23000.0
@export var contact_damage: float = 14.0
@export var hop_wave_damage: float = 12.0
@export var slam_damage: float = 20.0
@export var phase_two_threshold: float = 0.38

var current_hp: float = 23000.0
var max_hp: float = 23000.0

var _phase: int = 1
var _state: State = State.IDLE
var _state_time: float = 0.0
var _state_duration: float = 0.9
var _spawn_position: Vector3 = Vector3.ZERO
var _player: Node3D
var _visual: SlimeKingVisual
var _telegraph: SlimeTelegraph
var _minions: Array[SlimeMinion] = []
var _attack_queue: Array[String] = []
var _last_attack: String = ""
var _hop_from: Vector3 = Vector3.ZERO
var _hop_to: Vector3 = Vector3.ZERO
var _hop_height: float = 5.0
var _hops_remaining: int = 0
var _contact_cooldown: float = 0.0
var _wave_time: float = -1.0
var _wave_center: Vector3 = Vector3.ZERO
var _wave_radius: float = 5.0
var _defeated_emitted: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("boss")
	_rng.randomize()
	_spawn_position = global_position
	max_hp = base_max_hp
	current_hp = max_hp
	_visual = VisualScript.new() as SlimeKingVisual
	_visual.name = "Visual"
	add_child(_visual)
	_visual.setup(self)
	_telegraph = TelegraphScript.new() as SlimeTelegraph
	_telegraph.name = "Telegraph"
	add_child(_telegraph)
	_find_player()
	_set_state(State.IDLE, 0.9, "Saltitando")
	health_changed.emit(current_hp, max_hp)


func _exit_tree() -> void:
	_clear_minions()


func get_phase() -> int:
	return _phase


func get_state_name() -> String:
	match _state:
		State.IDLE: return "Saltitando"
		State.HOP_WINDUP: return "Preparando Salto"
		State.HOP_AIR: return "Salto Real"
		State.LAND_RECOVER: return "Recuperando o Fôlego"
		State.SLAM_WINDUP: return "Salto Alto"
		State.SLAM_AIR: return "Queda Real"
		State.SUMMON: return "Chamando Geleinhas"
		State.PHASE_TRANSITION: return "A Coroa Treme"
		State.DEFEATED: return "Derretido"
	return "Saltitando"


func minion_count() -> int:
	var count := 0
	for minion in _minions:
		if is_instance_valid(minion) and minion.active:
			count += 1
	return count


func apply_health_multiplier(multiplier: float) -> void:
	if multiplier <= 0.0:
		return
	var ratio := current_hp / maxf(1.0, max_hp)
	max_hp = base_max_hp * multiplier
	current_hp = max_hp * ratio
	health_changed.emit(current_hp, max_hp)


func reset_boss() -> void:
	_clear_minions()
	_phase = 1
	_defeated_emitted = false
	current_hp = max_hp
	global_position = _spawn_position
	rotation = Vector3.ZERO
	_contact_cooldown = 0.0
	_wave_time = -1.0
	_attack_queue.clear()
	_last_attack = ""
	_visual.reset_visual()
	_telegraph.hide_all()
	_find_player()
	_set_state(State.IDLE, 0.9, "Saltitando")
	phase_changed.emit(1)
	health_changed.emit(current_hp, max_hp)


func force_phase_two() -> void:
	if _state == State.DEFEATED or _phase >= 2:
		return
	current_hp = minf(current_hp, max_hp * phase_two_threshold)
	health_changed.emit(current_hp, max_hp)
	_enter_phase_two()


func defeat_boss() -> void:
	if _state == State.DEFEATED:
		return
	current_hp = 0.0
	health_changed.emit(current_hp, max_hp)
	_enter_defeated()


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, _hit_segment: Node3D = null) -> void:
	if _state == State.DEFEATED or amount <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	_visual.flash_hit()
	health_changed.emit(current_hp, max_hp)
	if current_hp <= 0.0:
		_enter_defeated()
	elif _phase == 1 and current_hp <= max_hp * phase_two_threshold:
		_enter_phase_two()


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_find_player()
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	_update_wave(delta)
	if _state == State.DEFEATED:
		return
	_state_time += delta
	var t := clampf(_state_time / maxf(0.01, _state_duration), 0.0, 1.0)

	match _state:
		State.IDLE:
			_visual.set_squash(1.0)
			_telegraph.show_shadow(global_position, 3.5)
			if _player != null:
				_visual.face_toward(_player.global_position, delta, 4.0)
			if _state_time >= _state_duration:
				_start_next_attack()
		State.HOP_WINDUP, State.SLAM_WINDUP:
			_visual.set_squash(lerpf(1.0, 0.68, t))
			_telegraph.show_shadow(global_position, 3.5)
			if _state_time >= _state_duration:
				_begin_air()
		State.HOP_AIR, State.SLAM_AIR:
			var flat := _hop_from.lerp(_hop_to, t)
			flat.y = sin(t * PI) * _hop_height
			global_position = flat
			_visual.set_squash(lerpf(1.28, 1.05, t))
			_telegraph.show_shadow(_hop_to, 3.2 + t * 0.8)
			if _state_time >= _state_duration:
				_land()
		State.LAND_RECOVER:
			_visual.set_squash(lerpf(0.62, 1.0, t))
			_telegraph.show_shadow(global_position, 3.5)
			if _state_time >= _state_duration:
				if _hops_remaining > 0:
					_hops_remaining -= 1
					_begin_hop(true)
				else:
					_set_state(State.IDLE, 0.55 if _phase == 2 else 0.85, "Saltitando")
		State.SUMMON:
			_visual.set_squash(1.0 + sin(t * PI) * 0.22)
			_telegraph.show_shadow(global_position, 3.5)
			if _state_time >= _state_duration:
				_set_state(State.IDLE, 0.6 if _phase == 2 else 0.9, "Saltitando")
		State.PHASE_TRANSITION:
			_visual.set_squash(1.0 + sin(t * PI * 3.0) * 0.18)
			_telegraph.show_shadow(global_position, 3.2)
			if _state_time >= _state_duration:
				_set_state(State.IDLE, 0.45, "Saltitando Rápido")

	_check_contact()


func _start_next_attack() -> void:
	if _attack_queue.is_empty():
		_attack_queue = ["hop", "hop", "slam", "summon"]
		_attack_queue.shuffle()
		if _attack_queue[0] == _last_attack and _attack_queue.size() > 1:
			var first: String = _attack_queue[0]
			_attack_queue[0] = _attack_queue[1]
			_attack_queue[1] = first
	var attack: String = str(_attack_queue.pop_front())
	_last_attack = attack
	match attack:
		"slam":
			_begin_slam()
		"summon":
			if minion_count() >= _minion_cap():
				_begin_hop(false)
			else:
				_begin_summon()
		_:
			_hops_remaining = 2 if _phase == 2 else 0
			_begin_hop(false)


func _begin_hop(chained: bool) -> void:
	var target := _player_pos()
	var to_target := target - global_position
	to_target.y = 0.0
	var max_step := 15.0 if _phase == 2 else 13.0
	if to_target.length() > max_step:
		target = global_position + to_target.normalized() * max_step
	_hop_to = _clamp_arena(target)
	_hop_height = 5.2
	_telegraph.show_landing(_hop_to, 4.3, Color(1.0, 0.55, 0.25))
	var windup := 0.42 if chained else (0.52 if _phase == 2 else 0.65)
	_set_state(State.HOP_WINDUP, windup, "Preparando Salto")


func _begin_slam() -> void:
	_hop_to = _clamp_arena(_player_pos())
	_hop_height = 11.0
	_telegraph.show_landing(_hop_to, 7.2, Color(1.0, 0.30, 0.22))
	_set_state(State.SLAM_WINDUP, 0.85 if _phase == 2 else 1.0, "Salto Alto")


func _begin_summon() -> void:
	_telegraph.hide_landing()
	_set_state(State.SUMMON, 0.85, "Chamando Geleinhas")
	_spawn_minions(3 if _phase == 2 else 2)


func _begin_air() -> void:
	_hop_from = global_position
	_hop_from.y = 0.0
	if _state == State.SLAM_WINDUP:
		_set_state(State.SLAM_AIR, 1.0 if _phase == 2 else 1.12, "Queda Real")
	else:
		_set_state(State.HOP_AIR, 0.58 if _phase == 2 else 0.68, "Salto Real")


func _land() -> void:
	global_position = Vector3(_hop_to.x, 0.0, _hop_to.z)
	var was_slam := _state == State.SLAM_AIR
	_telegraph.hide_landing()
	_visual.set_squash(0.58)
	if was_slam:
		_start_wave(7.6)
		_damage_player_in_radius(7.6, slam_damage)
		if _phase == 2:
			_spawn_minions(2)
		_set_state(State.LAND_RECOVER, 1.05, "Recuperando o Fôlego")
	else:
		_start_wave(5.0)
		_damage_player_in_radius(5.0, hop_wave_damage)
		_set_state(State.LAND_RECOVER, 0.55 if _hops_remaining > 0 else 0.8, "Recuperando o Fôlego")


func _spawn_minions(amount: int) -> void:
	var room := _minion_cap() - minion_count()
	var to_spawn := mini(amount, maxi(0, room))
	for i in range(to_spawn):
		var angle := _rng.randf() * TAU
		var offset := Vector3(sin(angle), 0.0, cos(angle)) * _rng.randf_range(3.8, 5.2)
		var pos := _clamp_arena(global_position + offset)
		var minion := _obtain_minion()
		minion.configure(pos, _player, 240.0, 2.9 if _phase == 2 else 2.6)


func _obtain_minion() -> SlimeMinion:
	for minion in _minions:
		if is_instance_valid(minion) and not minion.active:
			return minion
	var minion := MinionScript.new() as SlimeMinion
	minion.name = "SlimeMinion"
	add_child(minion)
	_minions.append(minion)
	return minion


func _minion_cap() -> int:
	return 6 if _phase == 2 else 4


func _clear_minions() -> void:
	for minion in _minions:
		if is_instance_valid(minion):
			minion.deactivate()
			minion.queue_free()
	_minions.clear()


func _enter_phase_two() -> void:
	if _phase >= 2 or _state == State.DEFEATED:
		return
	_phase = 2
	_attack_queue.clear()
	_hops_remaining = 0
	global_position.y = 0.0
	_telegraph.hide_landing()
	_visual.set_base_scale(0.92)
	_visual.set_phase_two()
	_set_state(State.PHASE_TRANSITION, 1.15, "A Coroa Treme")
	phase_changed.emit(2)


func _enter_defeated() -> void:
	_clear_minions()
	_telegraph.hide_all()
	global_position.y = 0.0
	_visual.set_defeated(true)
	_visual.set_active(false)
	_set_state(State.DEFEATED, 999.0, "Derretido")
	if not _defeated_emitted:
		_defeated_emitted = true
		defeated.emit()


func _set_state(next: State, duration: float, label: String) -> void:
	_state = next
	_state_time = 0.0
	_state_duration = duration
	state_changed.emit(label)


func _check_contact() -> void:
	if _player == null or _contact_cooldown > 0.0:
		return
	if _state == State.HOP_AIR or _state == State.SLAM_AIR:
		return
	var flat := _player.global_position - global_position
	flat.y = 0.0
	if flat.length() <= 3.9 and _player.global_position.y < 3.2:
		_contact_cooldown = 0.9
		_damage_player(contact_damage)


func _damage_player_in_radius(radius: float, amount: float) -> void:
	if _player == null:
		return
	var flat := _player.global_position - global_position
	flat.y = 0.0
	# Pular por cima da onda evita o dano: leitura simples para iniciante.
	if flat.length() <= radius and _player.global_position.y < 1.15:
		_damage_player(amount)


func _damage_player(amount: float) -> void:
	if _player != null and _player.has_method("take_damage"):
		_player.call("take_damage", amount, global_position)


func _start_wave(radius: float) -> void:
	_wave_time = 0.0
	_wave_center = global_position
	_wave_radius = radius


func _update_wave(delta: float) -> void:
	if _wave_time < 0.0:
		return
	_wave_time += delta
	var t := _wave_time / 0.42
	if t >= 1.0:
		_wave_time = -1.0
		_telegraph.hide_landing()
		return
	_telegraph.show_wave(_wave_center, lerpf(1.2, _wave_radius, t), Color(1.0, 0.42, 0.16))


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D


func _player_pos() -> Vector3:
	if _player == null:
		return global_position + Vector3(0, 0, 8)
	return _player.global_position


func _clamp_arena(pos: Vector3) -> Vector3:
	return Vector3(clampf(pos.x, -58.0, 58.0), 0.0, clampf(pos.z, -58.0, 58.0))
