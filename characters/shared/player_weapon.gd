extends Node

## Ataque primário + pool de projéteis (item 17).
##
## `attack_damage`, `attack_cooldown` e `projectile_speed` continuam sendo
## os valores efetivos da run (arma × personagem × upgrades), para DevMode,
## HUD e testes antigos seguirem lendo a mesma fachada. O padrão do tiro
## (contagem/dispersão/perfuração/explosão) vem de `weapon_config`.

const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")
const SummoningWhipScript := preload("res://core/summoning_whip.gd")
const MAX_POOLED_PROJECTILES := 80

@export var attack_cooldown: float = 0.2
@export var attack_damage: float = 35.0
@export var projectile_speed: float = 48.0

## Bônus temporário de zona do terreno (ex.: Círculos do Compasso).
var environment_damage_multiplier: float = 1.0
var environment_cooldown_multiplier: float = 1.0
## Itens comuns (etapa 30), escritos pelo RunBuild a cada recálculo.
var item_crit_chance: float = 0.0
var item_crit_damage: float = 0.0
var item_extra_projectile_chance: float = 0.0
var item_duration_multiplier: float = 1.0
var item_area_multiplier: float = 1.0
## Clone Imperfeito (etapa 37): cópia de cada projétil a 45%.
var amulet_clone_projectiles: bool = false
var weapon_config: Dictionary = WeaponCatalogScript.get_weapon(WeaponCatalogScript.DEFAULT_WEAPON_ID)

var _attack_timer: float = 0.0
var _whip: SummoningWhip
var _projectile_pool: Array[PlayerBolt] = []
var _pool_parent: Node


func _ready() -> void:
	_ensure_whip()


## Sistema do Chicote (etapa 32), filho top-level: espíritos/marcas não
## herdam transform do jogador e somem com a cena. Inativo nas outras armas.
func summoning_whip() -> SummoningWhip:
	_ensure_whip()
	return _whip


func _ensure_whip() -> void:
	if _whip != null and is_instance_valid(_whip):
		return
	_whip = SummoningWhipScript.new() as SummoningWhip
	_whip.name = "SummoningWhip"
	add_child(_whip)
	var body := get_parent() as CharacterBody3D
	if body != null:
		_whip.setup(body)
	_whip.set_active(weapon_id() == SummoningWhipScript.WEAPON_ID)


func set_weapon_config(weapon: Dictionary) -> void:
	if weapon.is_empty():
		weapon_config = WeaponCatalogScript.get_weapon(WeaponCatalogScript.DEFAULT_WEAPON_ID)
	else:
		weapon_config = WeaponCatalogScript.get_weapon(str(weapon.get("id", WeaponCatalogScript.DEFAULT_WEAPON_ID)))
	_attack_timer = minf(_attack_timer, attack_cooldown)
	_ensure_whip()
	_whip.set_active(weapon_id() == SummoningWhipScript.WEAPON_ID)


func weapon_id() -> String:
	return str(weapon_config.get("id", WeaponCatalogScript.DEFAULT_WEAPON_ID))


func tick(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	# Especial Chamado (etapa 32): ação própria remapeável, só com o
	# Chicote equipado e gameplay liberado (menus não disparam).
	if weapon_id() == SummoningWhipScript.WEAPON_ID \
			and InputMap.has_action("weapon_special") \
			and Input.is_action_just_pressed("weapon_special"):
		var input_manager := get_node_or_null("/root/InputManager")
		if input_manager == null or bool(input_manager.call("gameplay_input_allowed")):
			summoning_whip().try_special()


func can_fire() -> bool:
	return _attack_timer <= 0.0


func pool_size() -> int:
	_prune_pool()
	return _projectile_pool.size()


func active_projectile_count() -> int:
	_prune_pool()
	var count := 0
	for bolt in _projectile_pool:
		if bolt.active:
			count += 1
	return count


func clear_projectiles() -> void:
	_prune_pool()
	for bolt in _projectile_pool:
		bolt.deactivate()
	# Transição/restart: espíritos reagrupam e marcas de monstros limpam.
	if _whip != null and is_instance_valid(_whip) and _whip.is_active():
		_whip.clear_marks()
		_whip.recall_all(true)


func try_fire(body: CharacterBody3D, camera: Camera3D, visual_root: Node3D, first_person: bool = false) -> bool:
	if not can_fire():
		return false

	_attack_timer = attack_cooldown * clampf(environment_cooldown_multiplier, 0.45, 1.6)
	if weapon_id() == SummoningWhipScript.WEAPON_ID:
		# Sem projétil: arco do chicote + Marca do Condutor (etapa 32).
		var whip_damage := attack_damage * clampf(environment_damage_multiplier, 0.35, 2.0)
		summoning_whip().swing(camera, whip_damage)
		var flat_dir := -camera.global_transform.basis.z
		flat_dir.y = 0.0
		if flat_dir.length_squared() > 0.01 and body.velocity.length_squared() < 0.25:
			visual_root.rotation.y = atan2(flat_dir.x, flat_dir.z)
		return true
	var cam_origin := camera.global_position
	var cam_dir := -camera.global_transform.basis.z
	var aim_target := cam_origin + cam_dir * 65.0

	var space_state := body.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam_origin, aim_target)
	query.exclude = [body.get_rid()]
	query.collide_with_areas = true
	var hit := space_state.intersect_ray(query)
	var aim_distance := 65.0
	if not hit.is_empty():
		aim_target = hit.position
		aim_distance = cam_origin.distance_to(aim_target)
	aim_target = _apply_aim_assist(body, cam_origin, cam_dir, aim_target)

	var spawn_pos := body.global_position + Vector3(0.0, 1.25, 0.0)
	if first_person:
		# Nasce perto do viewmodel, mas nunca além da cobertura que a mira
		# já enxergou: encostado numa parede, o tiro não atravessa o bloco.
		var forward_offset := clampf(aim_distance - 0.10, 0.14, 0.62)
		spawn_pos = cam_origin + cam_dir * forward_offset \
			+ camera.global_transform.basis.x.normalized() * 0.16 \
			- camera.global_transform.basis.y.normalized() * 0.10
	var base_direction := aim_target - spawn_pos
	if base_direction.length_squared() < 0.001:
		base_direction = cam_dir
	base_direction = base_direction.normalized()
	var shot_damage := attack_damage * clampf(environment_damage_multiplier, 0.35, 2.0)
	var directions := _shot_directions(base_direction)
	# Cometa Gêmeo: chance de um projétil extra levemente desviado.
	if item_extra_projectile_chance > 0.0 and randf() < item_extra_projectile_chance:
		var side := base_direction.cross(Vector3.UP)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT
		side = side.normalized()
		var sign := 1.0 if randf() < 0.5 else -1.0
		directions.append((base_direction + side * 0.09 * sign).normalized())
	# Clone: cada direção ganha cópia levemente desviada a 45% do dano.
	# Pool continua com teto 80; se encher, cópias são as primeiras a faltar.
	var shot_entries: Array[Dictionary] = []
	for shot_direction in directions:
		shot_entries.append({"direction": shot_direction, "damage": shot_damage})
		if amulet_clone_projectiles:
			var clone_side := shot_direction.cross(Vector3.UP)
			if clone_side.length_squared() < 0.001:
				clone_side = Vector3.RIGHT
			clone_side = clone_side.normalized()
			shot_entries.append({
				"direction": (shot_direction + clone_side * 0.055).normalized(),
				"damage": shot_damage * 0.45,
			})
	var spawned := 0
	for entry in shot_entries:
		var shot_direction: Vector3 = entry["direction"]
		var bolt := _acquire_projectile(body.get_parent())
		if bolt == null:
			continue
		var bolt_config := weapon_config.duplicate(true)
		bolt_config["lifetime"] = float(bolt_config.get("lifetime", 2.0)) \
			* clampf(item_duration_multiplier, 1.0, 1.8)
		bolt_config["explosion_radius"] = float(bolt_config.get("explosion_radius", 0.0)) \
			* clampf(item_area_multiplier, 1.0, 1.8)
		bolt_config["item_crit_chance"] = item_crit_chance
		bolt_config["item_crit_damage"] = item_crit_damage
		bolt.setup_weapon(
			spawn_pos, shot_direction, float(entry["damage"]), projectile_speed,
			bolt_config, body.get_rid()
		)
		spawned += 1
	if spawned <= 0:
		_attack_timer = 0.0
		return false

	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		var pitch := randf_range(0.94, 1.06)
		match weapon_id():
			"scatter": pitch *= 0.82
			"rapid": pitch *= 1.18
			"lance": pitch *= 0.72
			"orb": pitch *= 0.62
		audio.call("play_sfx", "shoot", pitch)
	var flat_aim := Vector3(aim_target.x - spawn_pos.x, 0.0, aim_target.z - spawn_pos.z)
	if flat_aim.length_squared() > 0.01 and body.velocity.length_squared() < 0.25:
		visual_root.rotation.y = atan2(flat_aim.x, flat_aim.z)
	return true


func _shot_directions(base_direction: Vector3) -> Array[Vector3]:
	var count := maxi(1, int(weapon_config.get("projectile_count", 1)))
	var spread := deg_to_rad(maxf(0.0, float(weapon_config.get("spread_degrees", 0.0))))
	var result: Array[Vector3] = []
	if count == 1 and spread <= 0.0:
		result.append(base_direction)
		return result
	var right := base_direction.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(base_direction).normalized()
	if count > 1:
		# Leque determinístico e legível: -spread, centro, +spread.
		for i in range(count):
			var fraction := 0.0 if count == 1 else lerpf(-1.0, 1.0, float(i) / float(count - 1))
			var yaw := spread * fraction
			var pitch := spread * 0.16 * (1.0 - absf(fraction))
			result.append((base_direction + right * tan(yaw) + up * tan(pitch)).normalized())
	else:
		# Rajada: dispersão pequena aleatória dentro do cone.
		var yaw := randf_range(-spread, spread)
		var pitch := randf_range(-spread, spread) * 0.65
		result.append((base_direction + right * tan(yaw) + up * tan(pitch)).normalized())
	return result


func _acquire_projectile(parent: Node) -> PlayerBolt:
	if parent == null:
		return null
	_prune_pool()
	if _pool_parent != parent:
		# Troca de cena/segmento: projéteis antigos pertencem à cena antiga.
		_projectile_pool.clear()
		_pool_parent = parent
	for bolt in _projectile_pool:
		if not bolt.active:
			return bolt
	if _projectile_pool.size() >= MAX_POOLED_PROJECTILES:
		return null
	var bolt := PlayerBolt.new()
	parent.add_child(bolt)
	_projectile_pool.append(bolt)
	return bolt


func _prune_pool() -> void:
	for i in range(_projectile_pool.size() - 1, -1, -1):
		if not is_instance_valid(_projectile_pool[i]):
			_projectile_pool.remove_at(i)


## Mira assistida leve só no gamepad (item 14): puxa o ponto de mira em
## direção ao alvo válido mais próximo do centro da câmera, proporcional à
## configuração. Não escolhe alvo sozinha nem atravessa a mira do jogador:
## fora do cone de ~7° ou desligada, o tiro vai exatamente para a câmera.
func _apply_aim_assist(body: CharacterBody3D, cam_origin: Vector3, cam_dir: Vector3, aim_target: Vector3) -> Vector3:
	var input_manager := get_node_or_null("/root/InputManager")
	var settings := get_node_or_null("/root/GameSettings")
	if input_manager == null or settings == null:
		return aim_target
	if not bool(input_manager.call("is_gamepad_active")):
		return aim_target
	var strength := float(settings.call("get_float", "aim_assist"))
	if strength <= 0.001:
		return aim_target
	var best_pos := Vector3.ZERO
	var best_angle := deg_to_rad(7.0)
	var found := false
	for group_name in ["damageable", "boss_hurtbox"]:
		for node in body.get_tree().get_nodes_in_group(group_name):
			if not (node is Node3D) or not is_instance_valid(node):
				continue
			var target_pos := (node as Node3D).global_position + Vector3.UP * 0.6
			var to_target := target_pos - cam_origin
			var distance := to_target.length()
			if distance < 2.0 or distance > 65.0:
				continue
			var angle := cam_dir.angle_to(to_target / distance)
			if angle < best_angle:
				best_angle = angle
				best_pos = target_pos
				found = true
	if not found:
		return aim_target
	# Blend parcial: assiste a correção fina sem virar auto-aim.
	return aim_target.lerp(best_pos, clampf(strength, 0.0, 1.0) * 0.65)
