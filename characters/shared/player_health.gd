extends Node

signal hp_changed(current_hp: float, max_hp: float)
signal defeated

@export var max_hp: float = 100.0
@export var invulnerability_duration: float = 0.65

var current_hp: float = 100.0
var god_mode: bool = false
var _invuln_timer: float = 0.0


func _ready() -> void:
	current_hp = max_hp


func tick(delta: float) -> void:
	_invuln_timer = maxf(0.0, _invuln_timer - delta)


func reset_health() -> void:
	current_hp = max_hp
	_invuln_timer = 0.0
	hp_changed.emit(current_hp, max_hp)


func take_damage(
	amount: float,
	source_pos: Vector3,
	body: CharacterBody3D,
	dash_invulnerable: bool
) -> void:
	if god_mode or _invuln_timer > 0.0 or dash_invulnerable or current_hp <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	_invuln_timer = invulnerability_duration
	hp_changed.emit(current_hp, max_hp)

	var away := body.global_position - source_pos
	away.y = 0.0
	if away.length_squared() > 0.01:
		body.velocity += away.normalized() * 8.0

	if current_hp <= 0.0:
		defeated.emit()


func is_invulnerable() -> bool:
	return _invuln_timer > 0.0
