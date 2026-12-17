extends Node3D
class_name RunBuild

## Estado da build de uma run: stacks de upgrades, stats derivados e
## habilidades automáticas. Vive na arena (não no jogador) para o reset da
## run limpar tudo sem vazar upgrades para hub/próxima run.
##
## Stats são sempre recalculados de base + stacks, então personagens e loja
## futuros só precisam fornecer outra base/desbloqueios.

signal build_changed

const UpgradeCatalogScript := preload("res://core/upgrade_catalog.gd")

var stacks: Dictionary = {}
var run_coins: int = 0
var unlocked_upgrade_ids: Array = []
var rng := RandomNumberGenerator.new()

var _player: CharacterBody3D
var _run_manager: Node
var _base: Dictionary = {}
var _orbit_angle: float = 0.0
var _orbit_blades: Array[Dictionary] = []
var _orbit_hit_cooldowns: Dictionary = {}
var _nova_timer: float = 1.2
var _nova_visual: MeshInstance3D
var _nova_visual_age: float = 999.0
var _missile_timer: float = 1.0
var _missiles: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("run_build")
	rng.randomize()
	_build_nova_visual()


func setup(player: CharacterBody3D, run_manager: Node) -> void:
	_player = player
	_run_manager = run_manager
	if _base.is_empty():
		_capture_base_stats()
	_apply_stats(false)
	_refresh_orbit_blades()


func reset_build() -> void:
	stacks.clear()
	run_coins = 0
	_orbit_hit_cooldowns.clear()
	_nova_timer = 1.2
	_missile_timer = 1.0
	_clear_missiles()
	if _nova_visual != null:
		_nova_visual.visible = false
	_apply_stats(false)
	_refresh_orbit_blades()
	build_changed.emit()


func stack_count(upgrade_id: String) -> int:
	return int(stacks.get(upgrade_id, 0))


func draw_offers(count: int = 3) -> Array[Dictionary]:
	return UpgradeCatalogScript.draw_offers(stacks, count, rng, unlocked_upgrade_ids)


func can_apply(upgrade_id: String) -> bool:
	var upgrade := UpgradeCatalogScript.get_upgrade(upgrade_id)
	return not upgrade.is_empty() and UpgradeCatalogScript.is_available(
		upgrade, stacks, unlocked_upgrade_ids
	)


func apply_upgrade(upgrade_id: String) -> bool:
	if not can_apply(upgrade_id):
		return false
	var upgrade := UpgradeCatalogScript.get_upgrade(upgrade_id)
	stacks[upgrade_id] = stack_count(upgrade_id) + 1
	_apply_stats(true)
	if upgrade_id == "vitality":
		_heal_player(float(upgrade.get("value", 15.0)))
	elif upgrade_id == "fallback_heal":
		_heal_player(float(upgrade.get("value", 35.0)))
	elif upgrade_id == "fallback_coins":
		run_coins += int(upgrade.get("value", 10.0))
	_refresh_orbit_blades()
	build_changed.emit()
	return true


func dev_apply_random_upgrade() -> String:
	var offers := draw_offers(1)
	if offers.is_empty():
		return ""
	var upgrade_id := str(offers[0].get("id", ""))
	return upgrade_id if apply_upgrade(upgrade_id) else ""


## Aplica um stack de cada upgrade disponível (teste de build completa).
func dev_apply_all_upgrades() -> int:
	var applied := 0
	for upgrade in UpgradeCatalogScript.get_all():
		if apply_upgrade(str(upgrade.get("id", ""))):
			applied += 1
	return applied


func summary_text() -> String:
	if stacks.is_empty():
		return "Build: nenhuma melhoria ainda"
	var parts: Array[String] = []
	for upgrade in UpgradeCatalogScript.get_all():
		var count := stack_count(str(upgrade.get("id", "")))
		if count > 0:
			parts.append("%s ×%d" % [str(upgrade.get("name", "")), count])
	if run_coins > 0:
		parts.append("Moedas ×%d" % run_coins)
	return "Build: " + " • ".join(parts)


func damage_multiplier() -> float:
	return 1.0 + 0.12 * float(stack_count("damage"))


func _capture_base_stats() -> void:
	if _player == null:
		return
	var weapon := _player.get_node_or_null("Weapon")
	var health := _player.get_node_or_null("Health")
	_base = {
		"move_speed": float(_player.get("move_speed")),
		"sprint_speed": float(_player.get("sprint_speed")),
		"dash_cooldown": float(_player.get("dash_cooldown")),
		"attack_damage": float(weapon.get("attack_damage")) if weapon != null else 35.0,
		"attack_cooldown": float(weapon.get("attack_cooldown")) if weapon != null else 0.2,
		"projectile_speed": float(weapon.get("projectile_speed")) if weapon != null else 48.0,
		"max_hp": float(health.get("max_hp")) if health != null else 100.0,
	}


func _apply_stats(preserve_hp_ratio: bool) -> void:
	if _player == null or _base.is_empty():
		return
	var hp_ratio := 1.0
	if preserve_hp_ratio and float(_player.get("max_hp")) > 0.0:
		hp_ratio = clampf(float(_player.get("current_hp")) / float(_player.get("max_hp")), 0.0, 1.0)
	var move_mult := 1.0 + 0.06 * float(stack_count("move_speed"))
	_player.set("move_speed", float(_base["move_speed"]) * move_mult)
	_player.set("sprint_speed", float(_base["sprint_speed"]) * move_mult)
	_player.set(
		"dash_cooldown",
		float(_base["dash_cooldown"]) * pow(0.88, float(stack_count("dash_recharge")))
	)
	var weapon := _player.get_node_or_null("Weapon")
	if weapon != null:
		weapon.set("attack_damage", float(_base["attack_damage"]) * damage_multiplier())
		weapon.set(
			"attack_cooldown",
			float(_base["attack_cooldown"]) * pow(0.92, float(stack_count("cadence")))
		)
		weapon.set(
			"projectile_speed",
			float(_base["projectile_speed"]) * (1.0 + 0.15 * float(stack_count("projectile_speed")))
		)
	var health := _player.get_node_or_null("Health")
	if health != null:
		var new_max := float(_base["max_hp"]) + 15.0 * float(stack_count("vitality"))
		health.set("max_hp", new_max)
		health.set("armor_percent", minf(0.20, 0.04 * float(stack_count("armor"))))
		if preserve_hp_ratio:
			health.set("current_hp", minf(new_max, maxf(1.0, new_max * hp_ratio)))
		else:
			health.set("current_hp", minf(new_max, float(health.get("current_hp"))))
		if health.has_signal("hp_changed"):
			health.hp_changed.emit(float(health.get("current_hp")), new_max)
	if _run_manager != null and _run_manager.has_method("set_xp_modifiers"):
		_run_manager.call(
			"set_xp_modifiers",
			1.0 + 0.12 * float(stack_count("xp_gain")),
			2.5 * float(stack_count("magnet"))
		)


func _heal_player(amount: float) -> void:
	if _player == null:
		return
	var health := _player.get_node_or_null("Health")
	if health != null and health.has_method("heal"):
		health.call("heal", amount)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if float(_player.get("current_hp")) <= 0.0:
		return
	if _run_manager != null:
		var phase_name := str(_run_manager.call("phase_name"))
		if phase_name == "defeated" or phase_name == "victory":
			return
	var regen := 0.6 * float(stack_count("regen"))
	if regen > 0.0:
		_heal_player(regen * delta)
	_tick_orbit_blades(delta)
	_tick_nova(delta)
	_tick_missiles(delta)


# ---------------------------------------------------------------- habilidades

func _refresh_orbit_blades() -> void:
	var wanted := 0
	if stack_count("orbit_blades") > 0:
		wanted = mini(6, 1 + stack_count("orbit_blades"))
	while _orbit_blades.size() < wanted:
		var area := Area3D.new()
		area.name = "OrbitBlade"
		area.collision_layer = 0
		area.collision_mask = 1
		var shape_node := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.62
		shape_node.shape = sphere
		area.add_child(shape_node)
		var visual := MeshInstance3D.new()
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(0.16, 0.08, 1.05)
		visual.mesh = blade_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.95, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.85, 1.0)
		mat.emission_energy_multiplier = 2.6
		visual.material_override = mat
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(visual)
		add_child(area)
		area.area_entered.connect(_on_orbit_blade_area_entered)
		_orbit_blades.append({"area": area})
	for i in range(_orbit_blades.size()):
		var area: Area3D = _orbit_blades[i]["area"]
		var active := i < wanted
		area.visible = active
		area.set_deferred("monitoring", active)


func _tick_orbit_blades(delta: float) -> void:
	if stack_count("orbit_blades") <= 0:
		return
	_orbit_angle += delta * 2.9
	for key in _orbit_hit_cooldowns.keys():
		_orbit_hit_cooldowns[key] = float(_orbit_hit_cooldowns[key]) - delta
		if float(_orbit_hit_cooldowns[key]) <= 0.0:
			_orbit_hit_cooldowns.erase(key)
	var center := _player.global_position + Vector3(0.0, 1.0, 0.0)
	var active_count := mini(6, 1 + stack_count("orbit_blades"))
	for i in range(active_count):
		var angle := _orbit_angle + TAU * float(i) / float(active_count)
		var area: Area3D = _orbit_blades[i]["area"]
		area.global_position = center + Vector3(cos(angle) * 2.65, sin(_orbit_angle * 2.0 + float(i)) * 0.12, sin(angle) * 2.65)
		area.rotation.y = -angle


func _on_orbit_blade_area_entered(area: Area3D) -> void:
	var target_data := _damage_data_for_area(area)
	if target_data.is_empty():
		return
	var target: Node = target_data["target"]
	var key := target.get_instance_id()
	if _orbit_hit_cooldowns.has(key):
		return
	_orbit_hit_cooldowns[key] = 0.45
	var damage := (18.0 + 8.0 * float(stack_count("orbit_blades") - 1)) * damage_multiplier()
	target.call("take_damage", damage, area.global_position, target_data["segment"])


func _build_nova_visual() -> void:
	_nova_visual = MeshInstance3D.new()
	_nova_visual.name = "NovaPulseVisual"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	_nova_visual.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.65, 0.45, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.3, 1.0)
	mat.emission_energy_multiplier = 2.4
	_nova_visual.material_override = mat
	_nova_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nova_visual.visible = false
	add_child(_nova_visual)


func _tick_nova(delta: float) -> void:
	if _nova_visual_age < 0.45:
		_nova_visual_age += delta
		var t := clampf(_nova_visual_age / 0.45, 0.0, 1.0)
		var radius := lerpf(0.5, _nova_radius(), t)
		_nova_visual.scale = Vector3(radius, 1.0, radius)
		_nova_visual.visible = t < 1.0
	if stack_count("nova_pulse") <= 0:
		return
	_nova_timer -= delta
	if _nova_timer > 0.0:
		return
	_nova_timer = maxf(2.6, 4.5 - 0.35 * float(stack_count("nova_pulse") - 1))
	_fire_nova()


func _nova_radius() -> float:
	return 5.0 + 0.7 * float(maxi(0, stack_count("nova_pulse") - 1))


func _fire_nova() -> void:
	var center := _player.global_position + Vector3(0.0, 0.9, 0.0)
	_nova_visual.global_position = Vector3(center.x, 0.18, center.z)
	_nova_visual_age = 0.0
	_nova_visual.visible = true
	var damage := (28.0 + 14.0 * float(stack_count("nova_pulse") - 1)) * damage_multiplier()
	var damaged_refs: Dictionary = {}
	for area in _target_areas():
		if area.global_position.distance_to(center) > _nova_radius() + 0.8:
			continue
		var data := _damage_data_for_area(area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if damaged_refs.has(key):
			continue
		if _is_blocked_by_cover(center, area.global_position):
			continue
		damaged_refs[key] = true
		target.call("take_damage", damage, area.global_position, data["segment"])


func _tick_missiles(delta: float) -> void:
	_update_missiles(delta)
	if stack_count("seeker_missile") <= 0:
		return
	_missile_timer -= delta
	if _missile_timer > 0.0:
		return
	_missile_timer = maxf(1.6, 2.8 - 0.25 * float(stack_count("seeker_missile") - 1))
	_launch_missile()


func _launch_missile() -> bool:
	var target_area := _nearest_target_area(30.0)
	if target_area == null:
		return false
	var area := Area3D.new()
	area.name = "SeekerMissile"
	area.collision_layer = 0
	area.collision_mask = 1
	var shape_node := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	shape_node.shape = sphere
	area.add_child(shape_node)
	var visual := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.24
	cone.height = 0.85
	cone.radial_segments = 10
	visual.mesh = cone
	visual.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.62, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.12)
	mat.emission_energy_multiplier = 2.8
	visual.material_override = mat
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	area.add_child(visual)
	add_child(area)
	area.global_position = _player.global_position + Vector3(0.0, 1.65, 0.0)
	var missile := {
		"area": area,
		"target_area": target_area,
		"velocity": Vector3.UP * 7.0,
		"age": 0.0,
	}
	_missiles.append(missile)
	area.body_entered.connect(_on_missile_body_entered.bind(area))
	return true


func _update_missiles(delta: float) -> void:
	for i in range(_missiles.size() - 1, -1, -1):
		var missile := _missiles[i]
		var area: Area3D = missile["area"]
		if not is_instance_valid(area):
			_missiles.remove_at(i)
			continue
		missile["age"] = float(missile["age"]) + delta
		var target_area: Area3D = missile["target_area"]
		if target_area == null or not is_instance_valid(target_area) or not target_area.monitorable:
			target_area = _nearest_target_area(32.0)
			missile["target_area"] = target_area
		if target_area == null or float(missile["age"]) > 4.0:
			_explode_missile(i, false)
			continue
		var target_pos := target_area.global_position
		# Hurtboxes de monstros ficam na origem (y=0); mirar um pouco acima
		# evita o míssil bater no chão antes de chegar ao alvo.
		target_pos.y = maxf(target_pos.y, 0.85)
		var to_target := target_pos - area.global_position
		if to_target.length() <= 0.95:
			_explode_missile(i, true)
			continue
		var desired := to_target.normalized() * 24.0
		var velocity: Vector3 = missile["velocity"]
		velocity = velocity.move_toward(desired, delta * 46.0)
		missile["velocity"] = velocity
		area.global_position += velocity * delta
		if velocity.length_squared() > 0.01:
			area.look_at(area.global_position + velocity, Vector3.UP)


func _on_missile_body_entered(body: Node3D, missile_area: Area3D) -> void:
	if not (body is StaticBody3D):
		return
	for i in range(_missiles.size()):
		if _missiles[i]["area"] == missile_area:
			_explode_missile(i, false)
			return


func _explode_missile(index: int, apply_damage: bool) -> void:
	if index < 0 or index >= _missiles.size():
		return
	var missile := _missiles[index]
	var area: Area3D = missile["area"]
	var center := area.global_position
	_missiles.remove_at(index)
	area.queue_free()
	if not apply_damage:
		return
	var damage := (42.0 + 20.0 * float(stack_count("seeker_missile") - 1)) * damage_multiplier()
	var damaged_refs: Dictionary = {}
	for target_area in _target_areas():
		if target_area.global_position.distance_to(center) > 2.4:
			continue
		var data := _damage_data_for_area(target_area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if damaged_refs.has(key):
			continue
		if _is_blocked_by_cover(center, target_area.global_position):
			continue
		damaged_refs[key] = true
		target.call("take_damage", damage, center, data["segment"])


func _clear_missiles() -> void:
	for missile in _missiles:
		var area: Area3D = missile["area"]
		if is_instance_valid(area):
			area.queue_free()
	_missiles.clear()


# ------------------------------------------------------------------- alvos

func _target_areas() -> Array[Area3D]:
	var result: Array[Area3D] = []
	for group_name in ["damageable", "boss_hurtbox"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var area := node as Area3D
			if area != null and area.monitorable and not result.has(area):
				result.append(area)
	return result


func _damage_data_for_area(area: Area3D) -> Dictionary:
	if area == null or not area.monitorable:
		return {}
	var target: Node = null
	if area.is_in_group("boss_hurtbox"):
		target = area.get_meta("boss_ref", null)
	elif area.is_in_group("damageable"):
		target = area.get_meta("damageable_ref", null)
	if target == null or not is_instance_valid(target) or not target.has_method("take_damage"):
		return {}
	if "active" in target and not bool(target.get("active")):
		return {}
	if "dying" in target and bool(target.get("dying")):
		return {}
	return {"target": target, "segment": area.get_meta("segment_node", null)}


func _nearest_target_area(max_distance: float) -> Area3D:
	var best: Area3D = null
	var best_dist := max_distance
	var origin := _player.global_position + Vector3(0.0, 1.0, 0.0)
	for area in _target_areas():
		if _damage_data_for_area(area).is_empty():
			continue
		var dist := origin.distance_to(area.global_position)
		if dist < best_dist:
			best_dist = dist
			best = area
	return best


func _is_blocked_by_cover(from_pos: Vector3, to_pos: Vector3) -> bool:
	if from_pos.distance_to(to_pos) < 0.75:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = [_player.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return hit.get("collider") is StaticBody3D and from_pos.distance_to(hit["position"]) < from_pos.distance_to(to_pos) - 0.55
