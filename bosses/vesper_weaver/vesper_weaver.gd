extends Node3D
class_name VesperWeaver
## Vesper, a Tecelã do Eclipse — quarto boss, dona da Floresta 4.
##
## Look de gameplay diferente dos anteriores: controle de arena e
## posicionamento. Quatro âncoras sustentam fios perigosos; quebrá-las corta
## a teia e expõe o núcleo (dano aumentado, sem invulnerabilidade frustrante).
## Agulhas em leque, casulos/mariposas, anéis quebrados com espaços seguros
## e mergulho telegrafado completam o kit. Abaixo de 45% de HP, o Eclipse
## escurece a arena e círculos de luz segura viram o posicionamento central.
##
## Visual em vesper_visual.gd, âncoras em vesper_anchor.gd, casulos/mariposas
## em vesper_minion.gd, agulhas em vesper_projectile.gd e telegraphs em
## vesper_telegraph.gd; aqui ficam estados, padrões e o contrato de boss.

signal health_changed(current_hp: float, max_hp: float)
signal health_bars_changed
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

const VisualScript := preload("res://bosses/vesper_weaver/vesper_visual.gd")
const AnchorScript := preload("res://bosses/vesper_weaver/vesper_anchor.gd")
const MinionScript := preload("res://bosses/vesper_weaver/vesper_minion.gd")
const ProjectileScript := preload("res://bosses/vesper_weaver/vesper_projectile.gd")
const TelegraphScript := preload("res://bosses/vesper_weaver/vesper_telegraph.gd")

enum State {
	IDLE,
	NEEDLES,
	THREADS_WINDUP,
	THREADS_ACTIVE,
	GRID_WINDUP,
	GRID_ACTIVE,
	COCOONS,
	DIVE_WINDUP,
	DIVE_AIR,
	RECOVER,
	STUNNED,
	PHASE_TRANSITION,
	DEFEATED,
}

@export var base_max_hp: float = 56000.0
@export var contact_damage: float = 18.0
@export var needle_damage: float = 13.0
@export var thread_damage: float = 18.0
@export var grid_damage: float = 16.0
@export var dive_damage: float = 22.0
@export var eclipse_damage: float = 15.0
@export var anchor_base_hp: float = 1800.0
@export var phase_two_threshold: float = 0.45

var current_hp: float = 56000.0
var max_hp: float = 56000.0

var _phase: int = 1
var _state: State = State.IDLE
var _state_time: float = 0.0
var _state_duration: float = 1.0
var _spawn_position: Vector3 = Vector3.ZERO
var _player: Node3D
var _visual: VesperVisual
var _telegraph: VesperTelegraph
var _anchors: Array[VesperAnchor] = []
var _minions: Array[VesperMinion] = []
var _projectiles: Array[Node] = []
var _attack_queue: Array[String] = []
var _last_attack: String = ""
var _health_multiplier: float = 1.0
var _contact_cooldown: float = 0.0
var _strafe_direction: float = 1.0
var _strafe_timer: float = 4.0
var _defeated_emitted: bool = false
var _rng := RandomNumberGenerator.new()

# Padrões ativos.
var _needles_fired: bool = false
var _thread_angle: float = 0.0
var _thread_hit_done: bool = false
var _grid_center: Vector3 = Vector3.ZERO
var _grid_radii: Array[float] = [6.0, 12.0, 18.0]
var _grid_gaps: Array[float] = [0.0, 2.1, 4.2]
var _grid_hit_done: bool = false
var _dive_from: Vector3 = Vector3.ZERO
var _dive_to: Vector3 = Vector3.ZERO
var _dive_hit_done: bool = false

# Eclipse/ambiente.
var _eclipse_factor: float = 0.0
var _safe_circles: Array[Vector3] = []
var _safe_relocate_timer: float = 0.0
var _eclipse_pulse_timer: float = 5.0
var _env_node: WorldEnvironment
var _sun: DirectionalLight3D
var _fill: DirectionalLight3D
var _env_original: Dictionary = {}


func _ready() -> void:
	add_to_group("boss")
	_rng.randomize()
	_spawn_position = global_position
	max_hp = base_max_hp
	current_hp = max_hp
	_visual = VisualScript.new() as VesperVisual
	_visual.name = "Visual"
	add_child(_visual)
	_visual.setup(self)
	_telegraph = TelegraphScript.new() as VesperTelegraph
	_telegraph.name = "Telegraph"
	add_child(_telegraph)
	_capture_environment()
	_create_anchors()
	_find_player()
	_set_state(State.IDLE, 1.0, "Tecendo a Teia")
	health_changed.emit(current_hp, max_hp)
	health_bars_changed.emit()


func _exit_tree() -> void:
	_restore_environment()
	_clear_projectiles()
	_clear_minions()
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.deactivate()


func get_phase() -> int:
	return _phase


func get_state_name() -> String:
	match _state:
		State.IDLE: return "Tecendo a Teia"
		State.NEEDLES: return "Leque de Agulhas"
		State.THREADS_WINDUP: return "Fios Tensionando"
		State.THREADS_ACTIVE: return "Fios Cortantes"
		State.GRID_WINDUP: return "Tecendo Anéis"
		State.GRID_ACTIVE: return "Anéis da Teia"
		State.COCOONS: return "Casulos do Eclipse"
		State.DIVE_WINDUP: return "Mergulho da Tecelã"
		State.DIVE_AIR: return "Mergulho da Tecelã"
		State.RECOVER: return "Recolhendo os Fios"
		State.STUNNED: return "Núcleo Exposto!"
		State.PHASE_TRANSITION: return "O Eclipse Começa"
		State.DEFEATED: return "Teia Desfeita"
	return "Tecendo a Teia"


func get_health_bars() -> Array:
	var broken := broken_anchor_count()
	var label := "Âncoras %d/4" % (anchor_count() - broken)
	if core_exposed():
		label = "NÚCLEO ×%.2f  •  Âncoras %d/4" % [core_damage_multiplier(), anchor_count() - broken]
	elif _phase == 2:
		label = "ECLIPSE  •  Âncoras %d/4" % (anchor_count() - broken)
	return [{
		"label": label,
		"current": current_hp,
		"max": max_hp,
		"color": Color(1.0, 0.62, 0.18) if _phase == 1 else Color(0.72, 0.42, 1.0),
		"visible": true,
	}]


func anchor_count() -> int:
	var count := 0
	for anchor in _anchors:
		if is_instance_valid(anchor) and anchor.active:
			count += 1
	return count


func broken_anchor_count() -> int:
	var count := 0
	for anchor in _anchors:
		if is_instance_valid(anchor) and anchor.active and anchor.is_broken():
			count += 1
	return count


func core_exposed() -> bool:
	return broken_anchor_count() >= 2


func core_damage_multiplier() -> float:
	match broken_anchor_count():
		2: return 1.35
		3: return 1.60
		4: return 2.00
	return 1.0


func minion_count() -> int:
	var count := 0
	for minion in _minions:
		if is_instance_valid(minion) and minion.active and not minion.cocoon_state:
			count += 1
	return count


func cocoon_count() -> int:
	var count := 0
	for minion in _minions:
		if is_instance_valid(minion) and minion.active and minion.cocoon_state:
			count += 1
	return count


func eclipse_active() -> bool:
	return _phase == 2 and _state != State.DEFEATED


func safe_circle_count() -> int:
	return _safe_circles.size()


func apply_health_multiplier(multiplier: float) -> void:
	if multiplier <= 0.0:
		return
	_health_multiplier = multiplier
	var ratio := current_hp / maxf(1.0, max_hp)
	max_hp = base_max_hp * multiplier
	current_hp = max_hp * ratio
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.set_max_hp(anchor_base_hp * multiplier)
	health_changed.emit(current_hp, max_hp)
	health_bars_changed.emit()


func reset_boss() -> void:
	_clear_projectiles()
	_clear_minions()
	_phase = 1
	_defeated_emitted = false
	current_hp = max_hp
	global_position = _spawn_position
	rotation = Vector3.ZERO
	_contact_cooldown = 0.0
	_attack_queue.clear()
	_last_attack = ""
	_safe_circles.clear()
	_eclipse_factor = 0.0
	_restore_environment()
	_visual.reset_visual()
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.respawn_seconds = 14.0
			anchor.reset_anchor()
	_telegraph.hide_all()
	_find_player()
	_set_state(State.IDLE, 1.0, "Tecendo a Teia")
	phase_changed.emit(1)
	health_changed.emit(current_hp, max_hp)
	health_bars_changed.emit()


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
	# Boss sempre toma dano; quebrar âncoras só aumenta o dano no núcleo.
	var final_amount := amount * core_damage_multiplier()
	current_hp = maxf(0.0, current_hp - final_amount)
	_visual.flash_hit()
	health_changed.emit(current_hp, max_hp)
	health_bars_changed.emit()
	if current_hp <= 0.0:
		_enter_defeated()
	elif _phase == 1 and current_hp <= max_hp * phase_two_threshold:
		_enter_phase_two()


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_find_player()
	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	_update_eclipse(delta)
	if _state == State.DEFEATED:
		_telegraph.hide_all()
		return
	_state_time += delta
	var t := clampf(_state_time / maxf(0.01, _state_duration), 0.0, 1.0)

	match _state:
		State.IDLE:
			_update_hover_movement(delta)
			if _state_time >= _state_duration:
				_start_next_attack()
		State.NEEDLES:
			_update_hover_movement(delta * 0.45)
			if not _needles_fired and _state_time >= 0.62:
				_needles_fired = true
				_fire_needle_fan()
			if _state_time >= _state_duration:
				_set_state(State.RECOVER, 0.75, "Recolhendo os Fios")
		State.THREADS_WINDUP:
			_thread_angle += delta * (0.82 if _phase == 2 else 0.55)
			if _state_time >= _state_duration:
				_thread_hit_done = false
				_set_state(State.THREADS_ACTIVE, 0.78, "Fios Cortantes")
		State.THREADS_ACTIVE:
			_thread_angle += delta * (1.05 if _phase == 2 else 0.72)
			_check_thread_damage()
			if _state_time >= _state_duration:
				_set_state(State.RECOVER, 0.85, "Recolhendo os Fios")
		State.GRID_WINDUP:
			if _state_time >= _state_duration:
				_grid_hit_done = false
				_set_state(State.GRID_ACTIVE, 0.72, "Anéis da Teia")
		State.GRID_ACTIVE:
			_check_grid_damage()
			if _state_time >= _state_duration:
				_set_state(State.RECOVER, 0.85, "Recolhendo os Fios")
		State.COCOONS:
			_update_hover_movement(delta * 0.35)
			if _state_time >= _state_duration:
				_set_state(State.RECOVER, 0.70, "Recolhendo os Fios")
		State.DIVE_WINDUP:
			_visual.set_hover_height(lerpf(4.35, 5.6, t))
			if _state_time >= _state_duration:
				_dive_from = global_position
				_dive_hit_done = false
				_set_state(State.DIVE_AIR, 0.72, "Mergulho da Tecelã")
		State.DIVE_AIR:
			global_position = _dive_from.lerp(_dive_to, t)
			_visual.set_hover_height(lerpf(5.6, 1.35, sin(t * PI)))
			_check_dive_damage()
			if _state_time >= _state_duration:
				_visual.set_hover_height(4.35)
				_set_state(State.RECOVER, 1.05, "Recolhendo os Fios")
		State.RECOVER:
			_update_hover_movement(delta * 0.65)
			if _state_time >= _state_duration:
				_set_state(State.IDLE, 0.55 if _phase == 2 else 0.85, "Tecendo a Teia")
		State.STUNNED:
			_visual.set_hover_height(lerpf(4.35, 2.4, minf(1.0, t * 2.0)))
			if _state_time >= _state_duration:
				_visual.set_hover_height(4.35)
				_set_state(State.IDLE, 0.45, "Tecendo a Teia")
		State.PHASE_TRANSITION:
			_visual.set_hover_height(4.35 + sin(t * PI) * 1.15)
			if _state_time >= _state_duration:
				_visual.set_hover_height(4.35)
				_set_state(State.IDLE, 0.55, "Tecendo a Teia")

	if _player != null and _state != State.DIVE_AIR:
		_visual.face_toward(_player.global_position, delta, 3.6)
	_check_contact()
	_update_telegraphs()


func _start_next_attack() -> void:
	if _attack_queue.is_empty():
		_attack_queue = ["needles", "threads", "cocoons", "grid", "dive"]
		_attack_queue.shuffle()
		if _attack_queue[0] == _last_attack and _attack_queue.size() > 1:
			var first: String = _attack_queue[0]
			_attack_queue[0] = _attack_queue[1]
			_attack_queue[1] = first
	var attack: String = str(_attack_queue.pop_front())
	_last_attack = attack
	match attack:
		"threads":
			_begin_threads()
		"cocoons":
			if minion_count() + cocoon_count() >= _minion_cap():
				_begin_needles()
			else:
				_begin_cocoons()
		"grid":
			_begin_grid()
		"dive":
			_begin_dive()
		_:
			_begin_needles()


func _begin_needles() -> void:
	_needles_fired = false
	_set_state(State.NEEDLES, 1.35, "Leque de Agulhas")


func _fire_needle_fan() -> void:
	if _player == null:
		return
	var origin := _visual.core_global_position()
	var target := _player.global_position + Vector3(0.0, 1.25, 0.0)
	var base_direction := target - origin
	base_direction.y = 0.0
	if base_direction.length_squared() < 0.001:
		base_direction = Vector3.FORWARD
	base_direction = base_direction.normalized()
	var count := 9 if _phase == 2 else 7
	var spread := deg_to_rad(58.0 if _phase == 2 else 48.0)
	for i in range(count):
		var fraction := 0.0 if count == 1 else float(i) / float(count - 1)
		var angle := lerpf(-spread * 0.5, spread * 0.5, fraction)
		var direction := base_direction.rotated(Vector3.UP, angle)
		var aim := origin + direction * 34.0
		aim.y = target.y
		var projectile := ProjectileScript.new() as VesperProjectile
		projectile.name = "VesperNeedle"
		projectile.top_level = true
		projectile.setup(origin, aim, 29.0 if _phase == 2 else 26.0, needle_damage, _phase == 2)
		add_child(projectile)
		_projectiles.append(projectile)


func _begin_threads() -> void:
	var to_player := _player_pos() - global_position
	_thread_angle = atan2(to_player.x, to_player.z)
	_thread_hit_done = false
	_set_state(State.THREADS_WINDUP, 1.08 if _phase == 2 else 1.22, "Fios Tensionando")


func _begin_grid() -> void:
	_grid_center = _clamp_arena(_player_pos())
	_grid_center.y = 0.12
	_grid_gaps.clear()
	for i in range(_grid_radii.size()):
		_grid_gaps.append(_rng.randf() * TAU)
	_grid_hit_done = false
	_set_state(State.GRID_WINDUP, 1.12 if _phase == 2 else 1.28, "Tecendo Anéis")


func _begin_cocoons() -> void:
	_set_state(State.COCOONS, 0.92, "Casulos do Eclipse")
	_spawn_cocoons(3 if _phase == 2 else 2)


func _begin_dive() -> void:
	var target := _clamp_arena(_player_pos())
	var direction := target - global_position
	direction.y = 0.0
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	_dive_to = _clamp_arena(target + direction * 13.0)
	_dive_hit_done = false
	_set_state(State.DIVE_WINDUP, 0.82 if _phase == 2 else 0.95, "Mergulho da Tecelã")


func _spawn_cocoons(amount: int) -> void:
	var room := _minion_cap() - minion_count() - cocoon_count()
	var to_spawn := mini(amount, maxi(0, room))
	for i in range(to_spawn):
		var angle := _rng.randf() * TAU
		var distance := _rng.randf_range(8.0, 13.5)
		var pos := _clamp_arena(_player_pos() + Vector3(sin(angle), 0.0, cos(angle)) * distance)
		var minion := _obtain_minion()
		minion.configure_cocoon(pos, _player, 320.0, 4.8 if _phase == 2 else 4.4, 1.9 if _phase == 2 else 2.25)


func _obtain_minion() -> VesperMinion:
	for minion in _minions:
		if is_instance_valid(minion) and not minion.active:
			return minion
	var minion := MinionScript.new() as VesperMinion
	minion.name = "VesperMinion"
	add_child(minion)
	_minions.append(minion)
	return minion


func _minion_cap() -> int:
	return 7 if _phase == 2 else 5


func _create_anchors() -> void:
	var positions := [
		Vector3(-23.0, 0.0, -23.0),
		Vector3(23.0, 0.0, -23.0),
		Vector3(23.0, 0.0, 23.0),
		Vector3(-23.0, 0.0, 23.0),
	]
	for pos in positions:
		var anchor := AnchorScript.new() as VesperAnchor
		anchor.name = "VesperAnchor"
		add_child(anchor)
		anchor.configure(pos, anchor_base_hp * _health_multiplier, 14.0)
		anchor.broken.connect(_on_anchor_broken)
		anchor.restored.connect(_on_anchor_restored)
		_anchors.append(anchor)


func _on_anchor_broken(_anchor: VesperAnchor) -> void:
	_visual.set_core_exposed(core_exposed())
	health_bars_changed.emit()
	if broken_anchor_count() >= 4 and _state != State.DEFEATED and _state != State.PHASE_TRANSITION:
		_set_state(State.STUNNED, 3.0, "Núcleo Exposto!")


func _on_anchor_restored(_anchor: VesperAnchor) -> void:
	_visual.set_core_exposed(core_exposed())
	health_bars_changed.emit()


func _enter_phase_two() -> void:
	if _phase >= 2 or _state == State.DEFEATED:
		return
	_phase = 2
	_attack_queue.clear()
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.respawn_seconds = 11.0
	_visual.set_eclipse(true)
	_visual.set_core_exposed(core_exposed())
	_relocate_safe_circles()
	_eclipse_pulse_timer = 5.0
	_safe_relocate_timer = 7.5
	_set_state(State.PHASE_TRANSITION, 1.45, "O Eclipse Começa")
	phase_changed.emit(2)
	health_bars_changed.emit()


func _enter_defeated() -> void:
	_clear_projectiles()
	_clear_minions()
	for anchor in _anchors:
		if is_instance_valid(anchor):
			anchor.deactivate()
	_safe_circles.clear()
	_restore_environment()
	_eclipse_factor = 0.0
	_visual.set_defeated(true)
	_telegraph.hide_all()
	_set_state(State.DEFEATED, 999.0, "Teia Desfeita")
	health_bars_changed.emit()
	if not _defeated_emitted:
		_defeated_emitted = true
		defeated.emit()


func _set_state(next: State, duration: float, label: String) -> void:
	_state = next
	_state_time = 0.0
	_state_duration = duration
	state_changed.emit(label)


func _update_hover_movement(delta: float) -> void:
	if _player == null:
		return
	_strafe_timer -= delta
	if _strafe_timer <= 0.0:
		_strafe_timer = _rng.randf_range(3.2, 5.2)
		_strafe_direction *= -1.0
	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	var distance := to_player.length()
	var radial := to_player.normalized() if distance > 0.01 else Vector3.FORWARD
	var tangent := Vector3(-radial.z, 0.0, radial.x) * _strafe_direction
	var desired_distance := 19.0 if _phase == 1 else 21.0
	var radial_speed := clampf((distance - desired_distance) * 0.55, -4.2, 5.0)
	var velocity := radial * radial_speed + tangent * (2.4 if _phase == 1 else 3.1)
	# Viés suave para o centro evita encurralar o boss na parede.
	velocity += -global_position.normalized() * clampf(global_position.length() * 0.035, 0.0, 1.6) if global_position.length() > 0.1 else Vector3.ZERO
	global_position = _clamp_arena(global_position + velocity * delta)
	global_position.y = 0.0


func _check_thread_damage() -> void:
	if _thread_hit_done or _player == null or _player.global_position.y > 2.35:
		return
	var center := Vector3(global_position.x, 1.0, global_position.z)
	for i in range(2):
		var angle := _thread_angle + float(i) * PI * 0.5
		var direction := Vector3(sin(angle), 0.0, cos(angle))
		var from_pos := center - direction * 36.0
		var to_pos := center + direction * 36.0
		if _distance_point_to_segment_2d(_player.global_position, from_pos, to_pos) <= 1.05:
			_thread_hit_done = true
			_damage_player(thread_damage)
			return


func _check_grid_damage() -> void:
	if _grid_hit_done or _player == null or _player.global_position.y > 1.55:
		return
	var offset := _player.global_position - _grid_center
	offset.y = 0.0
	var distance := offset.length()
	var angle := atan2(offset.x, offset.z)
	for i in range(_grid_radii.size()):
		if absf(distance - _grid_radii[i]) <= 0.88 and absf(angle_difference(angle, _grid_gaps[i])) > 0.42:
			_grid_hit_done = true
			_damage_player(grid_damage)
			return


func _check_dive_damage() -> void:
	if _dive_hit_done or _player == null:
		return
	var flat := _player.global_position - global_position
	flat.y = 0.0
	if flat.length() <= 3.25 and _player.global_position.y < 3.4:
		_dive_hit_done = true
		_damage_player(dive_damage)


func _check_contact() -> void:
	if _player == null or _contact_cooldown > 0.0 or _state == State.STUNNED:
		return
	var flat := _player.global_position - global_position
	flat.y = 0.0
	if flat.length() <= 3.05 and _player.global_position.y < 5.6:
		_contact_cooldown = 0.95
		_damage_player(contact_damage)


func _damage_player(amount: float) -> void:
	if _player != null and _player.has_method("take_damage"):
		_player.call("take_damage", amount, global_position)


func _update_eclipse(delta: float) -> void:
	var target := 1.0 if eclipse_active() else 0.0
	_eclipse_factor = move_toward(_eclipse_factor, target, delta * 0.72)
	_apply_eclipse_environment()
	if not eclipse_active() or _state == State.PHASE_TRANSITION or _state == State.DEFEATED:
		return
	_safe_relocate_timer -= delta
	if _safe_relocate_timer <= 0.0:
		_safe_relocate_timer = 7.5
		_relocate_safe_circles()
	_eclipse_pulse_timer -= delta
	if _eclipse_pulse_timer <= 0.0:
		_eclipse_pulse_timer = 5.0
		if _player != null and not _player_in_safe_circle() and _player.global_position.y < 2.6:
			_damage_player(eclipse_damage)


func _relocate_safe_circles() -> void:
	_safe_circles.clear()
	var center := _clamp_arena(_player_pos() * 0.45)
	for i in range(3):
		var angle := _rng.randf() * TAU + float(i) * TAU / 3.0
		var pos := _clamp_arena(center + Vector3(sin(angle), 0.0, cos(angle)) * _rng.randf_range(10.0, 22.0))
		pos.y = 0.10
		_safe_circles.append(pos)


func _player_in_safe_circle() -> bool:
	if _player == null:
		return false
	for center in _safe_circles:
		var flat := _player.global_position - center
		flat.y = 0.0
		if flat.length() <= 5.2:
			return true
	return false


func _update_telegraphs() -> void:
	var lines: Array = []
	var discs: Array = []
	var core_pos := _visual.core_global_position()
	for anchor in _anchors:
		if not is_instance_valid(anchor) or not anchor.active:
			continue
		var anchor_pos := anchor.global_position + Vector3(0.0, 2.85, 0.0)
		lines.append({
			"from": anchor_pos,
			"to": core_pos,
			"radius": 0.045 if not anchor.is_broken() else 0.028,
			"kind": "thread_broken" if anchor.is_broken() else "thread",
		})
	# Sombra legível do boss flutuante.
	discs.append({"center": Vector3(global_position.x, 0.06, global_position.z), "radius": 3.1, "kind": "shadow"})

	if _state == State.THREADS_WINDUP or _state == State.THREADS_ACTIVE:
		var kind := "danger" if _state == State.THREADS_ACTIVE else "warning"
		var center := Vector3(global_position.x, 1.0, global_position.z)
		for i in range(2):
			var angle := _thread_angle + float(i) * PI * 0.5
			var direction := Vector3(sin(angle), 0.0, cos(angle))
			lines.append({"from": center - direction * 36.0, "to": center + direction * 36.0, "radius": 0.14, "kind": kind})
	elif _state == State.GRID_WINDUP or _state == State.GRID_ACTIVE:
		var kind := "danger" if _state == State.GRID_ACTIVE else "warning"
		for i in range(_grid_radii.size()):
			_telegraph.append_broken_ring(lines, _grid_center, _grid_radii[i], _grid_gaps[i], 0.84, kind, 0.17)
	elif _state == State.DIVE_WINDUP:
		discs.append({"center": Vector3(_dive_to.x, 0.09, _dive_to.z), "radius": 4.2, "kind": "warning"})
		lines.append({
			"from": Vector3(global_position.x, 0.16, global_position.z),
			"to": Vector3(_dive_to.x, 0.16, _dive_to.z),
			"radius": 0.16,
			"kind": "warning",
		})

	if eclipse_active():
		for center in _safe_circles:
			discs.append({"center": center, "radius": 5.2, "kind": "safe"})
			_telegraph.append_ring(lines, center + Vector3(0.0, 0.05, 0.0), 5.2, "safe_ring", 0.10)
		if _eclipse_pulse_timer <= 1.0 and _state != State.PHASE_TRANSITION:
			discs.append({"center": Vector3(0.0, 0.045, 0.0), "radius": 62.0, "kind": "eclipse"})

	_telegraph.show_lines(lines)
	_telegraph.show_discs(discs)


func _capture_environment() -> void:
	var parent := get_parent()
	if parent == null:
		return
	_env_node = parent.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_sun = parent.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	_fill = parent.get_node_or_null("FillLight3D") as DirectionalLight3D
	if _env_node != null and _env_node.environment != null:
		var env := _env_node.environment
		_env_original = {
			"ambient_color": env.ambient_light_color,
			"ambient_energy": env.ambient_light_energy,
			"fog_color": env.fog_light_color,
			"fog_begin": env.fog_depth_begin,
			"fog_end": env.fog_depth_end,
			"sun_energy": _sun.light_energy if _sun != null else 1.0,
			"fill_energy": _fill.light_energy if _fill != null else 1.0,
		}


func _apply_eclipse_environment() -> void:
	if _env_original.is_empty() or _env_node == null or _env_node.environment == null:
		return
	var env := _env_node.environment
	var f := clampf(_eclipse_factor, 0.0, 1.0)
	env.ambient_light_color = (_env_original["ambient_color"] as Color).lerp(Color(0.34, 0.22, 0.58), f)
	env.ambient_light_energy = lerpf(float(_env_original["ambient_energy"]), float(_env_original["ambient_energy"]) * 0.62, f)
	env.fog_light_color = (_env_original["fog_color"] as Color).lerp(Color(0.16, 0.08, 0.30), f)
	env.fog_depth_begin = lerpf(float(_env_original["fog_begin"]), 34.0, f)
	env.fog_depth_end = lerpf(float(_env_original["fog_end"]), 108.0, f)
	if _sun != null:
		_sun.light_energy = lerpf(float(_env_original["sun_energy"]), float(_env_original["sun_energy"]) * 0.52, f)
	if _fill != null:
		_fill.light_energy = lerpf(float(_env_original["fill_energy"]), float(_env_original["fill_energy"]) * 0.58, f)


func _restore_environment() -> void:
	if _env_original.is_empty():
		return
	var saved_factor := _eclipse_factor
	_eclipse_factor = 0.0
	_apply_eclipse_environment()
	_eclipse_factor = saved_factor


func _clear_projectiles() -> void:
	for projectile in _projectiles:
		if is_instance_valid(projectile):
			projectile.queue_free()
	_projectiles.clear()


func _clear_minions() -> void:
	for minion in _minions:
		if is_instance_valid(minion):
			minion.deactivate()
			minion.queue_free()
	_minions.clear()


func _find_player() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node3D


func _player_pos() -> Vector3:
	if _player == null:
		return global_position + Vector3(0.0, 0.0, 10.0)
	return _player.global_position


func _clamp_arena(pos: Vector3) -> Vector3:
	return Vector3(clampf(pos.x, -56.0, 56.0), 0.0, clampf(pos.z, -56.0, 56.0))


func _distance_point_to_segment_2d(point: Vector3, from_pos: Vector3, to_pos: Vector3) -> float:
	var segment := Vector2(to_pos.x - from_pos.x, to_pos.z - from_pos.z)
	var length_sq := segment.length_squared()
	if length_sq < 0.0001:
		return Vector2(point.x - from_pos.x, point.z - from_pos.z).length()
	var t := clampf(Vector2(point.x - from_pos.x, point.z - from_pos.z).dot(segment) / length_sq, 0.0, 1.0)
	var closest := Vector2(from_pos.x, from_pos.z) + segment * t
	return Vector2(point.x, point.z).distance_to(closest)
