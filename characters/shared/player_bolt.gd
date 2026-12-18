extends Area3D
class_name PlayerBolt

## Projétil primário reutilizável (item 17).
##
## Um único tipo pooled atende às cinco armas iniciais: o catálogo muda
## dano/cadência/velocidade/contagem/dispersão/perfuração/explosão/visual.
## Contratos de dano continuam os mesmos do resto do jogo:
## - `boss_hurtbox` + metadados `boss_ref`/`segment_node`;
## - `damageable` + metadados `damageable_ref`/`segment_node`;
## - `StaticBody3D` é cobertura (encerra o projétil; no Orbe, detona).
## Perfuração registra alvo+segmento para nunca repetir o mesmo segmento,
## e a explosão tem teto de alvos, falloff e checagem de cobertura.

@export var speed: float = 48.0
@export var damage: float = 35.0
@export var lifetime: float = 2.0

var direction: Vector3 = Vector3.FORWARD
var weapon_id: String = "bolt"
var active: bool = false

var _age: float = 0.0
var _pierce_left: int = 0
var _pierce_falloff: float = 1.0
var _current_damage: float = 35.0
var _explosion_radius: float = 0.0
var _explosion_max_targets: int = 1
var _hit_keys: Dictionary = {}
var _crit_chance: float = 0.0
var _crit_damage: float = 0.0
var _exploded: bool = false
var _owner_rid: RID
var _shape: CollisionShape3D
var _sphere_shape: SphereShape3D
var _visual: MeshInstance3D
var _material: StandardMaterial3D
var _sphere_mesh: SphereMesh
var _box_mesh: BoxMesh
var _prism_mesh: PrismMesh


func _ready() -> void:
	add_to_group("player_projectile")
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	_build_visual()
	deactivate()


## Compatibilidade com chamadas antigas/testes simples.
func setup(spawn_pos: Vector3, target_pos: Vector3, bolt_damage: float = 35.0, bolt_speed: float = 48.0) -> void:
	var delta_pos := target_pos - spawn_pos
	var dir := delta_pos.normalized() if delta_pos.length_squared() > 0.001 else Vector3.FORWARD
	setup_weapon(spawn_pos, dir, bolt_damage, bolt_speed, {
		"id": "bolt", "lifetime": 2.0, "visual": "bolt",
		"color": Color(0.35, 0.90, 1.0), "projectile_radius": 0.35,
	})


func setup_weapon(
		spawn_pos: Vector3,
		shot_direction: Vector3,
		shot_damage: float,
		shot_speed: float,
		weapon: Dictionary,
		owner_rid: RID = RID()
) -> void:
	weapon_id = str(weapon.get("id", "bolt"))
	damage = maxf(0.0, shot_damage)
	_current_damage = damage
	speed = maxf(1.0, shot_speed)
	lifetime = maxf(0.05, float(weapon.get("lifetime", 2.0)))
	direction = shot_direction.normalized() if shot_direction.length_squared() > 0.001 else Vector3.FORWARD
	_age = 0.0
	_pierce_left = maxi(0, int(weapon.get("pierce", 0)))
	_pierce_falloff = clampf(float(weapon.get("pierce_falloff", 1.0)), 0.05, 1.0)
	_explosion_radius = maxf(0.0, float(weapon.get("explosion_radius", 0.0)))
	_explosion_max_targets = maxi(1, int(weapon.get("explosion_max_targets", 1)))
	_crit_chance = clampf(float(weapon.get("item_crit_chance", 0.0)), 0.0, 0.60)
	_crit_damage = clampf(float(weapon.get("item_crit_damage", 0.0)), 0.0, 1.60)
	_hit_keys.clear()
	_exploded = false
	_owner_rid = owner_rid
	global_position = spawn_pos
	_orient_visual()
	_apply_visual(weapon)
	active = true
	visible = true
	set_physics_process(true)
	set_deferred("monitoring", true)
	set_deferred("monitorable", false)


func deactivate() -> void:
	active = false
	visible = false
	set_physics_process(false)
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)


func _physics_process(delta: float) -> void:
	if not active:
		return
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		if _explosion_radius > 0.0:
			_explode(global_position)
		deactivate()


func _on_area_entered(area: Area3D) -> void:
	if not active:
		return
	var hit := _hit_data_for_area(area)
	if hit.is_empty():
		return
	if _explosion_radius > 0.0:
		_explode(global_position)
		deactivate()
		return
	var key := str(hit["key"])
	if _hit_keys.has(key):
		return
	_hit_keys[key] = true
	_apply_damage(hit, _current_damage, global_position)
	if _pierce_left > 0:
		_pierce_left -= 1
		_current_damage *= _pierce_falloff
	else:
		deactivate()


func _on_body_entered(body: Node3D) -> void:
	if not active or not (body is StaticBody3D):
		return
	if _explosion_radius > 0.0:
		_explode(global_position)
	deactivate()


func _hit_data_for_area(area: Area3D) -> Dictionary:
	var target: Node = null
	var segment: Node = null
	var is_boss := false
	if area.is_in_group("boss_hurtbox"):
		target = area.get_meta("boss_ref", null)
		segment = area.get_meta("segment_node", null)
		is_boss = true
	elif area.is_in_group("damageable"):
		target = area.get_meta("damageable_ref", null)
		segment = area.get_meta("segment_node", null)
	if target == null or not is_instance_valid(target) or not target.has_method("take_damage"):
		return {}
	var segment_id := segment.get_instance_id() if segment != null and is_instance_valid(segment) else 0
	return {
		"target": target,
		"segment": segment,
		"area": area,
		"is_boss": is_boss,
		"key": "%d:%d" % [target.get_instance_id(), segment_id],
		"position": area.global_position,
	}


func _explode(center: Vector3) -> void:
	if _exploded:
		return
	_exploded = true
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	for group_name in ["damageable", "boss_hurtbox"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not (node is Area3D) or not is_instance_valid(node):
				continue
			var area := node as Area3D
			if not area.monitorable:
				continue
			var hit := _hit_data_for_area(area)
			if hit.is_empty() or seen.has(str(hit["key"])):
				continue
			var target_pos: Vector3 = hit["position"]
			var distance := center.distance_to(target_pos)
			if distance > _explosion_radius + 0.45:
				continue
			if _blocked_by_cover(center, target_pos + Vector3.UP * 0.35):
				continue
			seen[str(hit["key"])] = true
			hit["distance"] = distance
			candidates.append(hit)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("distance", 0.0)) < float(b.get("distance", 0.0))
	)
	var applied := 0
	for hit in candidates:
		if applied >= _explosion_max_targets:
			break
		var fraction := clampf(float(hit.get("distance", 0.0)) / maxf(0.01, _explosion_radius), 0.0, 1.0)
		var falloff := lerpf(1.0, 0.55, fraction)
		_apply_damage(hit, damage * falloff, center, true)
		applied += 1
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("burst", center, Color(1.0, 0.72, 0.22), 1.65)
		polish.call("flash", Color(1.0, 0.62, 0.18), 0.10)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "hit", 0.62)


func _blocked_by_cover(from_pos: Vector3, to_pos: Vector3) -> bool:
	if from_pos.distance_squared_to(to_pos) < 0.04:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if _owner_rid.is_valid():
		query.exclude = [_owner_rid]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var collider: Object = hit.get("collider", null)
	if not (collider is StaticBody3D):
		return false
	return from_pos.distance_to(hit.get("position", to_pos)) < from_pos.distance_to(to_pos) - 0.30


func _apply_damage(hit: Dictionary, amount: float, hit_pos: Vector3, explosion: bool = false) -> void:
	var target: Node = hit["target"]
	if target == null or not is_instance_valid(target):
		return
	# Crítico de itens/amuletos: rolagem por acerto, base +75%.
	var final_amount := amount
	var crit := _crit_chance > 0.0 and randf() < _crit_chance
	if crit:
		final_amount = amount * (1.75 + _crit_damage)
	var build := get_tree().get_first_node_in_group("run_build") if is_inside_tree() else null
	if build != null and build.has_method("modify_outgoing_damage"):
		final_amount = float(build.call("modify_outgoing_damage", target, final_amount))
	target.call("take_damage", final_amount, hit_pos, hit.get("segment", null))
	# Proc ao acertar / roubo de vida vivem no RunBuild (anti-recursão lá).
	if build != null and build.has_method("on_player_hit"):
		build.call("on_player_hit", target, final_amount, hit_pos, hit.get("segment", null))
	_feedback(bool(hit.get("is_boss", false)), final_amount, hit_pos, explosion)


func _build_visual() -> void:
	_shape = CollisionShape3D.new()
	_sphere_shape = SphereShape3D.new()
	_sphere_shape.radius = 0.35
	_shape.shape = _sphere_shape
	add_child(_shape)

	_sphere_mesh = SphereMesh.new()
	_sphere_mesh.radius = 0.22
	_sphere_mesh.height = 0.44
	_sphere_mesh.radial_segments = 12
	_sphere_mesh.rings = 6
	_box_mesh = BoxMesh.new()
	_box_mesh.size = Vector3(0.16, 0.16, 0.72)
	_prism_mesh = PrismMesh.new()
	_prism_mesh.size = Vector3(0.34, 0.34, 0.95)

	_material = StandardMaterial3D.new()
	_material.albedo_color = Color(0.45, 0.92, 1.0)
	_material.emission_enabled = true
	_material.emission = Color(0.25, 0.85, 1.0)
	_material.emission_energy_multiplier = 4.5
	_material.roughness = 0.15

	_visual = MeshInstance3D.new()
	_visual.mesh = _sphere_mesh
	_visual.material_override = _material
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visual)


func _apply_visual(weapon: Dictionary) -> void:
	if _visual == null:
		return
	var color: Color = weapon.get("color", Color(0.35, 0.90, 1.0))
	_material.albedo_color = color
	_material.emission = color
	_sphere_shape.radius = clampf(float(weapon.get("projectile_radius", 0.35)), 0.12, 0.75)
	match str(weapon.get("visual", "bolt")):
		"scatter":
			_visual.mesh = _prism_mesh
			_visual.scale = Vector3(0.72, 0.72, 0.72)
			_material.emission_energy_multiplier = 3.8
		"rapid":
			_visual.mesh = _box_mesh
			_visual.scale = Vector3(0.72, 0.72, 0.82)
			_material.emission_energy_multiplier = 3.6
		"lance":
			_visual.mesh = _prism_mesh
			_visual.scale = Vector3(0.82, 0.82, 1.75)
			_material.emission_energy_multiplier = 4.8
		"orb":
			_visual.mesh = _sphere_mesh
			_visual.scale = Vector3.ONE * 1.75
			_material.emission_energy_multiplier = 5.2
		_:
			_visual.mesh = _sphere_mesh
			_visual.scale = Vector3.ONE
			_material.emission_energy_multiplier = 4.5


func _orient_visual() -> void:
	if direction.length_squared() < 0.001:
		return
	var target := global_position + direction
	var up := Vector3.UP
	if absf(direction.normalized().dot(Vector3.UP)) > 0.96:
		up = Vector3.FORWARD
	look_at(target, up)


func _feedback(is_boss: bool, amount: float, hit_pos: Vector3, explosion: bool = false) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and not explosion:
		audio.call("play_sfx", "hit", randf_range(0.92, 1.08))
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("damage_number", hit_pos, amount,
			Color(1.0, 0.82, 0.35) if is_boss else Color.WHITE, is_boss)
		polish.call("burst", hit_pos,
			Color(1.0, 0.75, 0.35) if is_boss else Color(0.55, 0.92, 1.0),
			0.85 if explosion else 0.55)
		if is_boss and not explosion:
			polish.call("hitstop", 0.035, 0.12)
