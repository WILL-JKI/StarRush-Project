extends Node3D
class_name DestroyerSerpent

## Controlador/fachada do Destroyer Serpent.
##
## As responsabilidades vivem nos componentes filhos da cena:
## - `Health` (destroyer_health.gd): HP e fase atual.
## - `Body` (destroyer_body.gd): visual procedural, segmentos, hurtboxes,
##   telegraph/laser e flash de hit.
## - `Movement` (destroyer_movement.gd): cabeça, trajetória e posicionamento
##   dos segmentos.
## - `Attacks` (destroyer_attacks.gd): máquina de estados e padrões de ataque.
##
## A raiz mantém os exports de balanceamento, o contrato mínimo de boss
## (grupo "boss", current_hp/max_hp, take_damage/reset_boss e sinais) e os
## métodos opcionais de multiplicador/DevMode.

signal health_changed(current_hp: float, max_hp: float)
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

@export_group("Structure")
@export var segment_count: int = 76
@export var segment_spacing: float = 1.75
@export var body_radius: float = 1.25

@export_group("Combat")
@export var max_hp: float = 26000.0:
	get:
		return _health.max_hp if _health != null else _initial_max_hp
	set(value):
		_initial_max_hp = value
		if _health != null:
			_health.max_hp = value
@export var contact_damage: float = 18.0
@export var projectile_damage: float = 12.0
@export var projectile_speed: float = 24.0
@export var projectile_interval: float = 0.8
@export var laser_damage: float = 22.0
@export var laser_track_speed: float = 11.5

@export_group("Movement")
@export var base_speed: float = 28.0
@export var charge_speed: float = 36.0
@export var turn_speed: float = 2.8
@export var arena_bounds: float = 58.0

@export_group("Phase 2")
@export var phase2_hp_threshold: float = 0.10
@export var phase2_scale_multiplier: float = 2.0
@export var phase2_transition_duration: float = 1.2
@export var phase2_speed_multiplier: float = 1.18

var current_hp: float:
	get:
		return _health.current_hp if _health != null else _initial_max_hp
	set(value):
		if _health != null:
			_health.current_hp = value

var phase: int:
	get:
		return _health.phase if _health != null else 1

var size_scale: float = 1.0
var target_player: Node3D

var _initial_max_hp: float = 26000.0

@onready var _health: Node = $Health
@onready var _body: Node3D = $Body
@onready var _movement: Node = $Movement
@onready var _attacks: Node = $Attacks


func _ready() -> void:
	add_to_group("boss")
	_health.configure(_initial_max_hp)
	_body.setup(self)
	_movement.setup(self, _body)
	_attacks.setup(self, _body, _movement)
	_body.build()
	_movement.reset_pose()
	_find_player()
	_attacks.enter_state(_attacks.State.UNDERGROUND_APPROACH)
	phase_changed.emit(phase)
	health_changed.emit(current_hp, max_hp)


func reset_boss() -> void:
	_health.reset_health()
	size_scale = 1.0
	_body.reset_visuals()
	_movement.reset_pose()
	_attacks.enter_state(_attacks.State.UNDERGROUND_APPROACH)
	phase_changed.emit(phase)
	health_changed.emit(current_hp, max_hp)


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, hit_segment: Node3D = null) -> void:
	if _attacks.is_defeated() or _attacks.is_in_phase_transition():
		return
	var outcome: int = _health.apply_damage(amount, phase2_hp_threshold)
	health_changed.emit(current_hp, max_hp)

	if hit_segment != null:
		var idx: int = _body.segments.find(hit_segment)
		if idx >= 0:
			_body.flash_segment(idx, 0.1)

	if outcome == _health.DamageOutcome.PHASE_TWO:
		_attacks.enter_state(_attacks.State.PHASE_TRANSITION)
	elif outcome == _health.DamageOutcome.DEFEATED:
		_attacks.enter_state(_attacks.State.DEFEATED)


func apply_health_multiplier(multiplier: float) -> void:
	_health.apply_multiplier(multiplier)
	health_changed.emit(current_hp, max_hp)


func force_phase_two() -> void:
	if phase >= 2 or _attacks.is_defeated() or _attacks.is_in_phase_transition():
		return
	var target_hp := max_hp * phase2_hp_threshold
	if current_hp > target_hp:
		take_damage(current_hp - target_hp)


func defeat_boss() -> void:
	if _attacks.is_defeated():
		return
	_health.current_hp = 0.0
	health_changed.emit(current_hp, max_hp)
	_attacks.enter_state(_attacks.State.DEFEATED)


func is_defeated() -> bool:
	return _attacks != null and _attacks.is_defeated()


func get_player_xz() -> Vector3:
	if target_player != null and is_instance_valid(target_player):
		return Vector3(target_player.global_position.x, 0.0, target_player.global_position.z)
	return Vector3.ZERO


## Chamado pelo componente de ataques ao entrar na fase 2; devolve o HP do
## início da transição para o refill interpolado.
func begin_phase_two() -> float:
	return _health.begin_phase_two()


func notify_health_changed() -> void:
	health_changed.emit(current_hp, max_hp)


func notify_state_changed(state_name: String) -> void:
	state_changed.emit(state_name)


func notify_phase_changed(new_phase: int) -> void:
	phase_changed.emit(new_phase)


func notify_defeated() -> void:
	defeated.emit()


func _physics_process(delta: float) -> void:
	if target_player == null or not is_instance_valid(target_player):
		_find_player()
	_body.update_flash_timers(delta)
	_attacks.tick(delta)


func _find_player() -> void:
	target_player = get_tree().get_first_node_in_group("player") as Node3D
