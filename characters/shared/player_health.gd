extends Node

signal hp_changed(current_hp: float, max_hp: float)
signal defeated
signal damaged(amount: float, shield_absorbed: float, source_pos: Vector3)
signal healed(amount: float)

@export var max_hp: float = 100.0
@export var invulnerability_duration: float = 0.65

var current_hp: float = 100.0
var god_mode: bool = false
## Redução percentual de dano vinda da build da run (0.0 a 0.75).
var armor_percent: float = 0.0
## Modificadores de modo (item 16, ex.: Canhão de Vidro). Arena define por run.
var damage_taken_multiplier: float = 1.0
## Escudo temporário de item da run: absorve dano antes do HP/armadura.
var shield_hp: float = 0.0
var shield_timer: float = 0.0
## Teto de escudo: 60 base (consumível/Bram) + itens comuns (etapa 30).
var shield_capacity: float = 60.0
var _invuln_timer: float = 0.0


func _ready() -> void:
	current_hp = max_hp


func tick(delta: float) -> void:
	_invuln_timer = maxf(0.0, _invuln_timer - delta)
	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		if shield_timer <= 0.0:
			shield_hp = 0.0


func reset_health() -> void:
	current_hp = max_hp
	_invuln_timer = 0.0
	shield_hp = 0.0
	shield_timer = 0.0
	hp_changed.emit(current_hp, max_hp)


func take_damage(
	amount: float,
	source_pos: Vector3,
	body: CharacterBody3D,
	dash_invulnerable: bool
) -> void:
	if god_mode or _invuln_timer > 0.0 or dash_invulnerable or current_hp <= 0.0:
		return
	var remaining := amount * clampf(damage_taken_multiplier, 0.5, 2.0)
	if shield_hp > 0.0 and shield_timer > 0.0:
		var absorbed := minf(shield_hp, remaining)
		shield_hp -= absorbed
		remaining -= absorbed
		if remaining <= 0.0:
			_invuln_timer = invulnerability_duration
			damaged.emit(0.0, absorbed, source_pos)
			return
	var reduced_amount := remaining * (1.0 - clampf(armor_percent, 0.0, 0.75))
	current_hp = maxf(0.0, current_hp - reduced_amount)
	_invuln_timer = invulnerability_duration
	hp_changed.emit(current_hp, max_hp)
	damaged.emit(reduced_amount, amount - remaining, source_pos)

	var away := body.global_position - source_pos
	away.y = 0.0
	if away.length_squared() > 0.01:
		body.velocity += away.normalized() * 8.0

	if current_hp <= 0.0:
		defeated.emit()


func is_invulnerable() -> bool:
	return _invuln_timer > 0.0


func heal(amount: float) -> float:
	if amount <= 0.0 or current_hp <= 0.0:
		return 0.0
	var before := current_hp
	current_hp = minf(max_hp, current_hp + amount)
	if current_hp != before:
		hp_changed.emit(current_hp, max_hp)
		healed.emit(current_hp - before)
	return current_hp - before


func grant_shield(amount: float, duration: float = 20.0) -> void:
	shield_hp = minf(maxf(60.0, shield_capacity), shield_hp + maxf(0.0, amount))
	shield_timer = maxf(shield_timer, duration)
