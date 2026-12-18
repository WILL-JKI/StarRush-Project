extends Node3D
class_name RunEnemy

## Monstro procedural da fase de preparação.
##
## Movimento manual (sem CharacterBody) para sustentar horda com baixo custo:
## persegue o jogador no plano XZ, recebe um vetor de separação calculado
## pelo RunManager e causa dano de contato por distância com cooldown próprio.
## A hurtbox Area3D entra nos grupos "enemy_hurtbox" e "damageable" com
## metadados damageable_ref/segment_node, o mesmo padrão dos bosses.

signal died(enemy: RunEnemy)
## Dano efetivo após escudo/blindagem, limitado ao HP restante (estatísticas).
signal damage_taken(enemy: RunEnemy, amount: float)
signal summon_requested(enemy: RunEnemy, count: int)
signal projectile_requested(enemy: RunEnemy, from_pos: Vector3, target_pos: Vector3, damage: float)
signal exploded(enemy: RunEnemy, center: Vector3, radius: float, damage: float, self_destruct: bool)

const ARCHETYPES := {
	"chaser": {
		"max_hp": 58.0, "speed": 3.7, "contact_damage": 8.0, "xp_value": 2,
		"radius": 0.78, "height": 0.85, "color": Color(0.08, 0.46, 0.16),
	},
	"swift": {
		"max_hp": 32.0, "speed": 5.6, "contact_damage": 6.0, "xp_value": 2,
		"radius": 0.55, "height": 1.05, "color": Color(0.10, 0.72, 0.85),
	},
	"tank": {
		"max_hp": 230.0, "speed": 2.15, "contact_damage": 15.0, "xp_value": 7,
		"radius": 1.28, "height": 1.65, "color": Color(0.30, 0.12, 0.58),
	},
	# Atirador: mantém ~15m, telegrafa e dispara; cobertura bloqueia o tiro.
	"shooter": {
		"max_hp": 78.0, "speed": 2.65, "contact_damage": 7.0, "xp_value": 3,
		"radius": 0.65, "height": 1.25, "color": Color(0.72, 0.85, 0.10),
	},
	# Investidor: telegrafa a linha e avança rápido; sair da linha evita.
	"charger": {
		"max_hp": 105.0, "speed": 3.05, "contact_damage": 11.0, "xp_value": 4,
		"radius": 0.72, "height": 1.05, "color": Color(0.92, 0.42, 0.10),
	},
	# Escudeiro: dano frontal fortemente reduzido; flanquear/atacar por trás.
	"shieldbearer": {
		"max_hp": 175.0, "speed": 2.30, "contact_damage": 10.0, "xp_value": 5,
		"radius": 0.90, "height": 1.55, "color": Color(0.32, 0.45, 0.62),
	},
	# Invocador: fica atrás, gera perseguidores com cap e acelera aliados perto.
	"summoner": {
		"max_hp": 140.0, "speed": 2.40, "contact_damage": 8.0, "xp_value": 6,
		"radius": 0.78, "height": 1.60, "color": Color(0.85, 0.20, 0.75),
	},
	# Explosivo: aproxima, acende o pavio com telegraph e detona em área.
	"bomber": {
		"max_hp": 52.0, "speed": 4.1, "contact_damage": 5.0, "xp_value": 3,
		"radius": 0.62, "height": 0.95, "color": Color(0.95, 0.18, 0.16),
	},
}

const ELITE_MODIFIERS := {
	"swift": {"name": "Veloz", "symbol": "»", "color": Color(0.25, 0.90, 1.0)},
	"armored": {"name": "Blindado", "symbol": "⬢", "color": Color(0.85, 0.88, 0.95)},
	"explosive": {"name": "Explosivo", "symbol": "✹", "color": Color(1.0, 0.45, 0.15)},
	"regenerating": {"name": "Regenerador", "symbol": "+", "color": Color(0.35, 1.0, 0.45)},
}

## IDs de pool dos terrenos -> arquétipo + tinta. IDs desconhecidos caem
## para "chaser" com a cor de destaque do terreno.
const POOL_ARCHETYPES := {
	"forest_slime": "chaser",
	"forest_sprite": "swift",
	"forest_wolf": "swift",
	"rune_acolyte": "tank",
	"eclipse_moth": "swift",
	"thread_acolyte": "tank",
	"forest_spitter": "shooter",
	"thorn_charger": "charger",
	"bark_shieldbearer": "shieldbearer",
	"spore_summoner": "summoner",
	"ember_bomber": "bomber",
}

## Provocação do Guardião do Chicote (etapa 32): alvo estático barato
## (sem varrer grupos por monstro/frame). Só monstros da preparação são
## provocados; bosses ignoram. Limpo pelo SummoningWhip ao cair/desativar.
static var _taunt_node: Node = null
static var _taunt_pos: Vector3 = Vector3.ZERO
static var _taunt_radius: float = 0.0


static func set_taunt(node: Node, pos: Vector3, radius: float) -> void:
	_taunt_node = node
	_taunt_pos = pos
	_taunt_radius = radius


static func clear_taunt(node: Node) -> void:
	if _taunt_node == node:
		_taunt_node = null
		_taunt_radius = 0.0


static func taunt_active() -> bool:
	return _taunt_node != null and is_instance_valid(_taunt_node)


static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}
static var _shared_shapes: Dictionary = {}

var archetype: String = "chaser"
var pool_id: String = ""
var max_hp: float = 58.0
var current_hp: float = 58.0
var speed: float = 3.7
var contact_damage: float = 8.0
var xp_value: int = 1
var radius: float = 0.78
var active: bool = false
var dying: bool = false
var is_elite: bool = false
var elite_modifier: String = ""
var event_id: String = ""
var summoner_owner_id: int = 0
var death_awards: bool = true
## Custo no orçamento do diretor de pressão (etapa 29); o RunManager
## preenche no spawn a partir do arquétipo/elite.
var threat_cost: float = 1.2
var last_damage_was_frontal_block: bool = false

var _player: Node3D
var _separation: Vector3 = Vector3.ZERO
var _contact_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _death_timer: float = 0.0
var _bob_phase: float = 0.0
## Flags pré-computadas no configure (etapa 31): evita comparar string e
## alocar array literal (`archetype in [...]`) por monstro por frame.
var _bob_speed: float = 4.5
var _bob_amplitude: float = 0.16
var _squash_amount: float = 0.03
var _heavy_push: bool = false
var _visual_key: String = ""
var _visual: Node3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _base_scale: Vector3 = Vector3.ONE
var _damage_multiplier: float = 1.0
var _state: String = "chase"
var _state_timer: float = 0.0
var _ability_cooldown: float = 0.0
var _charge_direction: Vector3 = Vector3.FORWARD
var _strafe_sign: float = 1.0
var _freeze_timer: float = 0.0
var _slow_timer: float = 0.0
var _slow_factor: float = 0.0
var _buff_timer: float = 0.0
var _since_damage: float = 99.0
var _telegraph: MeshInstance3D
var _aura_ring: MeshInstance3D
var _elite_label: Label3D


static func archetype_for_pool(pool_entry: String) -> String:
	return str(POOL_ARCHETYPES.get(pool_entry, "chaser"))


func _ready() -> void:
	add_to_group("run_enemy")
	_build_nodes()
	visible = false
	set_physics_process(false)


## (Re)ativa o monstro a partir do pool com stats já escalados.
func configure(
	pool_entry: String,
	spawn_pos: Vector3,
	player: Node3D,
	hp_multiplier: float,
	damage_multiplier: float,
	speed_multiplier: float,
	accent: Color,
	options: Dictionary = {}
) -> void:
	pool_id = pool_entry
	archetype = str(options.get("archetype", archetype_for_pool(pool_entry)))
	if not ARCHETYPES.has(archetype):
		archetype = "chaser"
	var cfg: Dictionary = ARCHETYPES[archetype]
	elite_modifier = str(options.get("elite_modifier", ""))
	is_elite = elite_modifier != "" and ELITE_MODIFIERS.has(elite_modifier)
	if not is_elite:
		elite_modifier = ""
	event_id = str(options.get("event_id", ""))
	summoner_owner_id = int(options.get("summoner_owner_id", 0))
	death_awards = true
	last_damage_was_frontal_block = false
	_damage_multiplier = damage_multiplier
	max_hp = float(cfg["max_hp"]) * hp_multiplier
	speed = float(cfg["speed"]) * speed_multiplier
	contact_damage = float(cfg["contact_damage"]) * damage_multiplier
	xp_value = int(cfg["xp_value"])
	radius = float(cfg["radius"])
	if is_elite:
		max_hp *= 4.5
		contact_damage *= 1.6
		xp_value = xp_value * 5 + 10
		radius *= 1.45
		if elite_modifier == "swift":
			speed *= 1.38
			contact_damage *= 1.25
	current_hp = max_hp
	_player = player
	global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	_separation = Vector3.ZERO
	_contact_cooldown = 0.25
	_flash_timer = 0.0
	_death_timer = 0.0
	_bob_phase = randf() * TAU
	_bob_speed = 7.0 if archetype == "swift" or archetype == "bomber" else 4.5
	_bob_amplitude = 0.05 if archetype == "tank" or archetype == "shieldbearer" else 0.16
	_squash_amount = 0.07 if archetype == "chaser" else 0.03
	_heavy_push = archetype == "tank" or archetype == "shieldbearer" \
		or archetype == "summoner"
	_state = "chase"
	_state_timer = 0.0
	_ability_cooldown = randf_range(1.0, 2.2)
	_strafe_sign = -1.0 if randf() < 0.5 else 1.0
	_freeze_timer = 0.0
	_slow_timer = 0.0
	_slow_factor = 0.0
	_buff_timer = 0.0
	_since_damage = 99.0
	active = true
	dying = false
	visible = true
	set_physics_process(true)
	_rebuild_visual(cfg, accent)
	_hurtbox.set_deferred("monitoring", true)
	_hurtbox.set_deferred("monitorable", true)
	_hurtbox.set_meta("damageable_ref", self)
	_hurtbox.set_meta("segment_node", self)
	scale = Vector3.ONE


func deactivate() -> void:
	active = false
	dying = false
	is_elite = false
	elite_modifier = ""
	event_id = ""
	summoner_owner_id = 0
	threat_cost = 0.0
	_freeze_timer = 0.0
	_slow_timer = 0.0
	_slow_factor = 0.0
	if _telegraph != null:
		_telegraph.visible = false
	visible = false
	set_physics_process(false)
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", false)
		_hurtbox.set_deferred("monitorable", false)
	if is_inside_tree():
		global_position = Vector3(0.0, -50.0, 0.0)


func set_separation(value: Vector3) -> void:
	_separation = value


func freeze(duration: float) -> void:
	_freeze_timer = maxf(_freeze_timer, duration)


## Lentidão de habilidades (gelo/espinhos). Elites resistem a parte do efeito;
## o fator guardado já é o efetivo para o HUD/testes lerem via slow_factor().
func apply_slow(factor: float, duration: float) -> void:
	if not active or dying or factor <= 0.0 or duration <= 0.0:
		return
	var effective := clampf(factor, 0.0, 0.75)
	if is_elite:
		effective *= 0.55
	if effective >= _slow_factor or _slow_timer <= 0.0:
		_slow_factor = effective
	_slow_timer = maxf(_slow_timer, duration)


func slow_factor() -> float:
	return _slow_factor if _slow_timer > 0.0 else 0.0


func apply_summoner_buff(duration: float = 0.6) -> void:
	_buff_timer = maxf(_buff_timer, duration)


func is_frozen() -> bool:
	return _freeze_timer > 0.0


func elite_display_name() -> String:
	if not is_elite:
		return ""
	return "Elite %s" % str(ELITE_MODIFIERS[elite_modifier]["name"])


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, _hit_segment: Node3D = null) -> void:
	if not active or dying or amount <= 0.0:
		return
	var effective := amount
	last_damage_was_frontal_block = false
	# Escudeiro: o escudo só protege a frente. hit_pos no centro (habilidades
	# em área) não conta como frontal; tiro vindo de trás passa inteiro.
	if archetype == "shieldbearer" and hit_pos != Vector3.ZERO:
		var from_hit := hit_pos - global_position
		from_hit.y = 0.0
		if from_hit.length() > 0.35:
			var facing := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
			if facing.dot(from_hit.normalized()) > 0.45:
				effective *= 0.15
				last_damage_was_frontal_block = true
	if is_elite and elite_modifier == "armored":
		effective *= 0.55
	var applied := minf(effective, maxf(0.0, current_hp))
	current_hp -= effective
	damage_taken.emit(self, applied)
	_since_damage = 0.0
	_flash_timer = 0.12
	if _flash_shell != null:
		_flash_shell.material_override = _shared_material(Color(1, 1, 1, 0.55))
		_flash_shell.visible = true
	# Pequeno empurrão para o tiro "pesar" sem física.
	if hit_pos != Vector3.ZERO:
		var push := global_position - hit_pos
		push.y = 0.0
		if push.length_squared() > 0.001:
			var push_amount := 0.06 if _heavy_push or is_elite else 0.22
			global_position += push.normalized() * push_amount
	if current_hp <= 0.0:
		_die()


func _die(self_destruct: bool = false) -> void:
	if dying:
		return
	dying = true
	death_awards = not self_destruct
	_death_timer = 0.22
	if _telegraph != null:
		_telegraph.visible = false
	# Explosivo detona ao morrer; elite explosivo também. Autodestruição do
	# bomber não concede abate/XP, mas a explosão continua perigosa.
	if archetype == "bomber" or (is_elite and elite_modifier == "explosive"):
		var blast_radius := 4.1 if archetype == "bomber" else 4.8
		var blast_damage := 18.0 * _damage_multiplier
		if is_elite:
			blast_damage *= 1.35
		exploded.emit(self, global_position, blast_radius, blast_damage, self_destruct)
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", false)
		_hurtbox.set_deferred("monitorable", false)
	died.emit(self)


func _physics_process(delta: float) -> void:
	if not active:
		return
	if dying:
		_death_timer -= delta
		var t := clampf(_death_timer / 0.22, 0.0, 1.0)
		scale = Vector3.ONE * maxf(0.05, t) * (1.55 if is_elite else 1.0)
		rotation.y += delta * 14.0
		if _death_timer <= 0.0:
			deactivate()
		return
	if _freeze_timer > 0.0:
		_freeze_timer -= delta
		if _flash_shell != null:
			_flash_shell.material_override = _shared_material(Color(0.45, 0.90, 1.0, 0.50))
			_flash_shell.visible = _freeze_timer > 0.0
		return

	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	_ability_cooldown = maxf(0.0, _ability_cooldown - delta)
	_buff_timer = maxf(0.0, _buff_timer - delta)
	_slow_timer = maxf(0.0, _slow_timer - delta)
	if _slow_timer <= 0.0:
		_slow_factor = 0.0
	_since_damage += delta
	if is_elite and elite_modifier == "regenerating" and _since_damage > 2.0 and current_hp > 0.0:
		current_hp = minf(max_hp, current_hp + max_hp * 0.012 * delta)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false

	if _player == null or not is_instance_valid(_player):
		return
	# Guardião do Chicote provoca monstros num raio: eles perseguem e
	# batem nele em vez do jogador (atirador continua mirando no jogador).
	var taunted := taunt_active() \
		and global_position.distance_to(_taunt_pos) <= _taunt_radius
	var target_pos := _taunt_pos if taunted else _player.global_position
	var to_player := target_pos - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var dir := to_player / dist if dist > 0.05 else Vector3.FORWARD
	var effective_speed := speed * (1.16 if _buff_timer > 0.0 else 1.0) * (1.0 - slow_factor())
	var move := _behavior_move(delta, dir, dist, effective_speed)
	move += _separation
	# Não atravessa o jogador: para na borda de contato (exceto investida).
	if _state == "charging":
		global_position += move * delta
	elif dist > radius + (1.35 if taunted else 0.55):
		global_position += move * delta
	else:
		global_position += _separation * delta * 0.6
	global_position.x = clampf(global_position.x, -66.0, 66.0)
	global_position.z = clampf(global_position.z, -66.0, 66.0)
	global_position.y = 0.0
	if dist > 0.05 and _state != "charging":
		rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), minf(1.0, delta * 8.0))
	_update_telegraph(dir, dist)

	_bob_phase += delta * _bob_speed
	if _visual != null:
		var bob := absf(sin(_bob_phase)) * _bob_amplitude
		_visual.position.y = bob
		var squash := 1.0 + sin(_bob_phase * 2.0) * _squash_amount
		if _state == "fuse":
			squash = 1.0 + sin(_age_pulse() * 28.0) * 0.16
		_visual.scale = Vector3(2.0 - squash, squash, 2.0 - squash) * _base_scale
	if _aura_ring != null:
		_aura_ring.rotation.y += delta * 1.8

	var contact_range := radius + (1.05 if _state == "charging" else 0.85)
	if _contact_cooldown <= 0.0 and dist <= contact_range:
		_contact_cooldown = 0.9
		var dmg := contact_damage * (1.45 if _state == "charging" else 1.0)
		if _buff_timer > 0.0:
			dmg *= 1.10
		if taunted and _taunt_node != null and _taunt_node.has_method("take_damage"):
			_taunt_node.call("take_damage", dmg, global_position)
		elif _player.has_method("take_damage"):
			_player.call("take_damage", dmg, global_position)


func _age_pulse() -> float:
	return Time.get_ticks_msec() / 1000.0


## Movimento/habilidade por arquétipo. Retorna velocidade desejada (sem
## separação). Estados temporários usam _state/_state_timer.
func _behavior_move(delta: float, dir: Vector3, dist: float, effective_speed: float) -> Vector3:
	match archetype:
		"shooter":
			return _shooter_move(delta, dir, dist, effective_speed)
		"charger":
			return _charger_move(delta, dir, dist, effective_speed)
		"summoner":
			return _summoner_move(delta, dir, dist, effective_speed)
		"bomber":
			return _bomber_move(delta, dir, dist, effective_speed)
		_:
			return dir * effective_speed if dist > 0.05 else Vector3.ZERO


func _shooter_move(delta: float, dir: Vector3, dist: float, effective_speed: float) -> Vector3:
	if _state == "aiming":
		_state_timer -= delta
		if _state_timer <= 0.0:
			_state = "chase"
			_ability_cooldown = 2.6
			var from := global_position + Vector3(0.0, 1.15, 0.0) + dir * 0.7
			var target := _player.global_position + Vector3(0.0, 0.95, 0.0)
			projectile_requested.emit(self, from, target, 10.0 * _damage_multiplier * (1.5 if is_elite else 1.0))
		return Vector3.ZERO
	if _ability_cooldown <= 0.0 and dist >= 7.0 and dist <= 24.0:
		_state = "aiming"
		_state_timer = 0.55
		return Vector3.ZERO
	var preferred := 15.0
	var radial := Vector3.ZERO
	if dist > preferred + 1.5:
		radial = dir
	elif dist < preferred - 2.5:
		radial = -dir
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign * 0.45
	return (radial + tangent).normalized() * effective_speed if (radial + tangent).length_squared() > 0.001 else Vector3.ZERO


func _charger_move(delta: float, dir: Vector3, dist: float, effective_speed: float) -> Vector3:
	match _state:
		"windup":
			_state_timer -= delta
			rotation.y = atan2(dir.x, dir.z)
			if _state_timer <= 0.0:
				_state = "charging"
				_state_timer = 0.58
				_charge_direction = dir
				rotation.y = atan2(dir.x, dir.z)
			return Vector3.ZERO
		"charging":
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "recover"
				_state_timer = 0.85
				_ability_cooldown = 2.4
			return _charge_direction * 15.0
		"recover":
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = "chase"
			return Vector3.ZERO
		_:
			if _ability_cooldown <= 0.0 and dist >= 6.5 and dist <= 17.0:
				_state = "windup"
				_state_timer = 0.65
				return Vector3.ZERO
			return dir * effective_speed


func _summoner_move(delta: float, dir: Vector3, dist: float, effective_speed: float) -> Vector3:
	if _ability_cooldown <= 0.0:
		_ability_cooldown = 5.0
		summon_requested.emit(self, 2)
	var preferred := 13.0
	if dist > preferred + 2.0:
		return dir * effective_speed
	if dist < preferred - 3.0:
		return -dir * effective_speed
	var tangent := Vector3(-dir.z, 0.0, dir.x) * _strafe_sign * 0.35
	return tangent * effective_speed


func _bomber_move(delta: float, dir: Vector3, dist: float, effective_speed: float) -> Vector3:
	if _state == "fuse":
		_state_timer -= delta
		if _state_timer <= 0.0:
			_die(true)
		return dir * effective_speed * 0.35
	if dist <= 3.1:
		_state = "fuse"
		_state_timer = 0.8
		return Vector3.ZERO
	return dir * effective_speed


func _update_telegraph(dir: Vector3, dist: float) -> void:
	if _telegraph == null:
		return
	var show := false
	var length := 1.0
	var width := 1.0
	var color := Color(1.0, 0.35, 0.2, 0.55)
	if archetype == "shooter" and _state == "aiming":
		show = true
		length = maxf(2.0, dist)
		width = 0.30
		color = Color(0.75, 1.0, 0.25, 0.78)
	elif archetype == "charger" and (_state == "windup" or _state == "charging"):
		show = true
		length = 10.0
		width = 1.5
		color = Color(1.0, 0.35, 0.2, 0.68)
	elif archetype == "bomber" and _state == "fuse":
		show = true
		length = 8.2
		width = 8.2
		color = Color(1.0, 0.2, 0.12, 0.35 + 0.25 * sin(_age_pulse() * 24.0))
	_telegraph.visible = show
	if not show:
		return
	var mat := _telegraph.material_override as StandardMaterial3D
	if mat != null:
		mat.albedo_color = color
		mat.emission = Color(color.r, color.g, color.b)
	if archetype == "bomber":
		# Disco, não quadrado: os cantos não mentem sobre o raio da explosão.
		_telegraph.mesh = _shared_mesh("telegraph_disc")
		_telegraph.position = Vector3(0.0, 0.06, 0.0)
		_telegraph.rotation = Vector3.ZERO
		_telegraph.scale = Vector3(length, 0.08, width)
	else:
		_telegraph.mesh = _shared_mesh("telegraph_box")
		# Caixa fina esticada à frente (+Z local) indicando a linha do ataque.
		_telegraph.position = Vector3(0.0, 0.08, length * 0.5)
		_telegraph.rotation = Vector3.ZERO
		_telegraph.scale = Vector3(width, 0.08, length)


func _build_nodes() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_hurtbox = Area3D.new()
	_hurtbox.name = "Hurtbox"
	_hurtbox.add_to_group("enemy_hurtbox")
	_hurtbox.add_to_group("damageable")
	var shape_node := CollisionShape3D.new()
	shape_node.name = "Shape"
	_hurtbox.add_child(shape_node)
	add_child(_hurtbox)
	_telegraph = MeshInstance3D.new()
	_telegraph.name = "Telegraph"
	_telegraph.mesh = _shared_mesh("telegraph_box")
	var tmat := StandardMaterial3D.new()
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(1.0, 0.35, 0.2, 0.55)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.3, 0.15)
	tmat.emission_energy_multiplier = 1.6
	_telegraph.material_override = tmat
	_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph.visible = false
	add_child(_telegraph)
	_elite_label = Label3D.new()
	_elite_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_elite_label.no_depth_test = true
	_elite_label.font_size = 64
	_elite_label.pixel_size = 0.0062
	_elite_label.outline_size = 12
	_elite_label.outline_modulate = Color(0.01, 0.02, 0.05, 0.95)
	_elite_label.visible = false
	add_child(_elite_label)


func _rebuild_visual(cfg: Dictionary, accent: Color) -> void:
	# Etapa 31: pool reutilizando o mesmo arquétipo/elite/terreno não
	# destrói e recria ~6 MeshInstance3D a cada spawn.
	var visual_key := archetype + "|" + elite_modifier + "|" + accent.to_html()
	if visual_key == _visual_key and _visual.get_child_count() > 0:
		if _flash_shell != null:
			_flash_shell.visible = false
		_elite_label.visible = is_elite
		_base_scale = Vector3.ONE * (1.55 if is_elite else 1.0)
		return
	_visual_key = visual_key
	for child in _visual.get_children():
		child.queue_free()
	var color: Color = cfg["color"]
	# Mistura leve com o destaque do terreno para o pool "pertencer" à fase.
	color = color.lerp(accent, 0.12)
	var height := float(cfg["height"])
	_base_scale = Vector3.ONE
	match archetype:
		"swift":
			_add_mesh("swift_body", color, Vector3(0, height * 0.55, 0))
			_add_mesh("swift_wing", color.lightened(0.35), Vector3(-0.46, height * 0.72, -0.08), Vector3(0, 0, 0.5))
			_add_mesh("swift_wing", color.lightened(0.35), Vector3(0.46, height * 0.72, -0.08), Vector3(0, 0, -0.5))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(-0.14, height * 0.72, 0.34))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(0.14, height * 0.72, 0.34))
		"tank":
			_add_mesh("tank_body", color, Vector3(0, height * 0.48, 0))
			_add_mesh("tank_horn", color.lightened(0.4), Vector3(-0.72, height * 0.92, 0), Vector3(0, 0, 0.7))
			_add_mesh("tank_horn", color.lightened(0.4), Vector3(0.72, height * 0.92, 0), Vector3(0, 0, -0.7))
			_add_mesh("eye_big", Color(1.0, 0.30, 0.25), Vector3(-0.34, height * 0.62, 1.02))
			_add_mesh("eye_big", Color(1.0, 0.30, 0.25), Vector3(0.34, height * 0.62, 1.02))
		"shooter":
			_add_mesh("shooter_body", color, Vector3(0, height * 0.52, 0))
			_add_mesh("shooter_cannon", color.darkened(0.35), Vector3(0, height * 0.72, 0.62), Vector3(PI * 0.5, 0, 0))
			_add_mesh("eye_big", Color(0.85, 1.0, 0.25), Vector3(0, height * 0.78, 0.48))
			_add_mesh("chaser_spike", color.lightened(0.3), Vector3(0, height * 1.08, -0.08), Vector3(-0.3, 0, 0))
		"charger":
			_add_mesh("charger_body", color, Vector3(0, height * 0.48, 0))
			_add_mesh("tank_horn", Color(1.0, 0.9, 0.65), Vector3(-0.42, height * 0.72, 0.55), Vector3(1.15, 0, 0.25))
			_add_mesh("tank_horn", Color(1.0, 0.9, 0.65), Vector3(0.42, height * 0.72, 0.55), Vector3(1.15, 0, -0.25))
			_add_mesh("eye", Color(1.0, 0.25, 0.15), Vector3(-0.24, height * 0.62, 0.62))
			_add_mesh("eye", Color(1.0, 0.25, 0.15), Vector3(0.24, height * 0.62, 0.62))
		"shieldbearer":
			_add_mesh("shield_body", color, Vector3(0, height * 0.48, -0.12))
			_add_mesh("shield_plate", Color(0.72, 0.82, 0.95), Vector3(0, height * 0.55, 0.72))
			_add_mesh("shield_crest", Color(1.0, 0.82, 0.30), Vector3(0, height * 0.72, 0.86))
			_add_mesh("eye", Color(0.10, 0.15, 0.30), Vector3(-0.26, height * 0.86, 0.42))
			_add_mesh("eye", Color(0.10, 0.15, 0.30), Vector3(0.26, height * 0.86, 0.42))
		"summoner":
			_add_mesh("summoner_body", color, Vector3(0, height * 0.50, 0))
			_add_mesh("summoner_hat", color.darkened(0.30), Vector3(0, height * 1.08, 0), Vector3(0.12, 0, 0.08))
			_add_mesh("summoner_orb", Color(0.95, 0.55, 1.0), Vector3(0.62, height * 0.82, 0.25))
			_add_mesh("eye_big", Color(1.0, 0.75, 1.0), Vector3(0, height * 0.72, 0.52))
		"bomber":
			_add_mesh("bomber_body", color, Vector3(0, height * 0.52, 0))
			_add_mesh("bomber_core", Color(1.0, 0.78, 0.20), Vector3(0, height * 0.52, 0.48))
			_add_mesh("chaser_spike", Color(0.25, 0.20, 0.18), Vector3(0, height * 1.05, 0), Vector3(0.25, 0, 0.2))
			_add_mesh("eye", Color(1.0, 0.9, 0.35), Vector3(-0.22, height * 0.72, 0.50))
			_add_mesh("eye", Color(1.0, 0.9, 0.35), Vector3(0.22, height * 0.72, 0.50))
		_:
			_add_mesh("chaser_body", color, Vector3(0, height * 0.5, 0))
			_add_mesh("chaser_spike", color.darkened(0.25), Vector3(0, height * 1.02, -0.1), Vector3(-0.35, 0, 0))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(-0.26, height * 0.62, 0.62))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(0.26, height * 0.62, 0.62))
	_flash_shell = _add_mesh("flash_" + archetype, Color(1, 1, 1, 0.55), Vector3(0, height * 0.52, 0))
	_flash_shell.visible = false
	_aura_ring = null
	if is_elite:
		var elite_color: Color = ELITE_MODIFIERS[elite_modifier]["color"]
		_add_mesh("elite_crown", elite_color, Vector3(0, height * 1.22, 0), Vector3(0, 0, 0.12))
		_aura_ring = _add_mesh("elite_aura", Color(elite_color.r, elite_color.g, elite_color.b, 0.50), Vector3(0, 0.10, 0))
		_elite_label.text = "%s %s" % [str(ELITE_MODIFIERS[elite_modifier].get("symbol", "★")), elite_display_name().to_upper()]
		_elite_label.modulate = elite_color.lightened(0.30)
		_elite_label.position = Vector3(0, height * 1.48, 0)
		_elite_label.visible = true
		_base_scale = Vector3.ONE * 1.55
	else:
		_elite_label.visible = false
		_base_scale = Vector3.ONE
	var shape_node := _hurtbox.get_node("Shape") as CollisionShape3D
	shape_node.shape = _shared_shape(archetype + ("_elite" if is_elite else ""), radius, height * (1.45 if is_elite else 1.0))
	shape_node.position = Vector3(0, height * 0.52, 0)


func _add_mesh(mesh_key: String, color: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = _shared_mesh(mesh_key)
	inst.material_override = _shared_material(color)
	inst.position = pos
	inst.rotation = rot
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(inst)
	return inst


static func _shared_mesh(key: String) -> Mesh:
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var mesh: Mesh
	match key:
		"chaser_body":
			var s := SphereMesh.new()
			s.radius = 0.78
			s.height = 1.25
			s.radial_segments = 12
			s.rings = 6
			mesh = s
		"chaser_spike":
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.22
			c.height = 0.55
			c.radial_segments = 8
			mesh = c
		"swift_body":
			var cap := CapsuleMesh.new()
			cap.radius = 0.42
			cap.height = 1.25
			cap.radial_segments = 10
			cap.rings = 4
			mesh = cap
		"swift_wing":
			var b := BoxMesh.new()
			b.size = Vector3(0.62, 0.05, 0.30)
			mesh = b
		"tank_body":
			var s2 := SphereMesh.new()
			s2.radius = 1.28
			s2.height = 2.05
			s2.radial_segments = 14
			s2.rings = 7
			mesh = s2
		"tank_horn":
			var c2 := CylinderMesh.new()
			c2.top_radius = 0.0
			c2.bottom_radius = 0.20
			c2.height = 0.95
			c2.radial_segments = 8
			mesh = c2
		"eye":
			var e := SphereMesh.new()
			e.radius = 0.11
			e.height = 0.22
			e.radial_segments = 8
			e.rings = 4
			mesh = e
		"eye_big":
			var e2 := SphereMesh.new()
			e2.radius = 0.17
			e2.height = 0.34
			e2.radial_segments = 8
			e2.rings = 4
			mesh = e2
		"shooter_body", "charger_body", "shield_body", "summoner_body", "bomber_body":
			var body := SphereMesh.new()
			body.radius = 0.78 if key != "shield_body" else 0.92
			body.height = 1.55 if key in ["shield_body", "summoner_body"] else 1.30
			body.radial_segments = 12
			body.rings = 6
			mesh = body
		"shooter_cannon":
			var cannon := CylinderMesh.new()
			cannon.top_radius = 0.16
			cannon.bottom_radius = 0.24
			cannon.height = 0.85
			cannon.radial_segments = 10
			mesh = cannon
		"shield_plate":
			var plate := BoxMesh.new()
			plate.size = Vector3(1.35, 1.55, 0.18)
			mesh = plate
		"shield_crest":
			var crest := BoxMesh.new()
			crest.size = Vector3(0.24, 1.05, 0.10)
			mesh = crest
		"summoner_hat":
			var hat := CylinderMesh.new()
			hat.top_radius = 0.02
			hat.bottom_radius = 0.58
			hat.height = 0.95
			hat.radial_segments = 12
			mesh = hat
		"summoner_orb", "bomber_core":
			var orb := SphereMesh.new()
			orb.radius = 0.24
			orb.height = 0.48
			orb.radial_segments = 10
			orb.rings = 5
			mesh = orb
		"elite_crown":
			var crown := CylinderMesh.new()
			crown.top_radius = 0.42
			crown.bottom_radius = 0.52
			crown.height = 0.34
			crown.radial_segments = 8
			mesh = crown
		"elite_aura":
			var aura := TorusMesh.new()
			aura.inner_radius = 0.95
			aura.outer_radius = 1.12
			aura.rings = 32
			aura.ring_segments = 6
			mesh = aura
		"flash_chaser", "flash_swift", "flash_tank", "flash_shooter", "flash_charger", "flash_shieldbearer", "flash_summoner", "flash_bomber":
			var f := SphereMesh.new()
			var r := 0.86
			if key == "flash_swift" or key == "flash_bomber":
				r = 0.62
			elif key == "flash_tank":
				r = 1.38
			elif key in ["flash_shieldbearer", "flash_summoner"]:
				r = 1.02
			f.radius = r
			f.height = r * 1.7
			f.radial_segments = 10
			f.rings = 5
			mesh = f
		"telegraph_box":
			var b2 := BoxMesh.new()
			b2.size = Vector3.ONE
			mesh = b2
		"telegraph_disc":
			var disc := CylinderMesh.new()
			disc.top_radius = 0.5
			disc.bottom_radius = 0.5
			disc.height = 1.0
			disc.radial_segments = 36
			mesh = disc
		_:
			var d := BoxMesh.new()
			d.size = Vector3.ONE
			mesh = d
	_shared_meshes[key] = mesh
	return mesh


static func _shared_material(color: Color) -> Material:
	var key := color.to_html()
	if _shared_materials.has(key):
		return _shared_materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.12
	_shared_materials[key] = mat
	return mat


static func _shared_shape(key: String, shape_radius: float, height: float) -> Shape3D:
	if _shared_shapes.has(key):
		return _shared_shapes[key]
	var sphere := SphereShape3D.new()
	sphere.radius = maxf(shape_radius, height * 0.55)
	_shared_shapes[key] = sphere
	return sphere
