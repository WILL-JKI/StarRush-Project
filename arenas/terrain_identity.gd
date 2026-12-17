extends Node3D
class_name TerrainIdentity

## Identidade jogável de cada terreno (item 12): props procedurais sólidos,
## hazard/benefício próprio e leitura visual consistente.
##
## Layouts são determinísticos e ficam longe do spawn do jogador (0, 22) e
## dos spawns dos bosses. Props são StaticBody3D, portanto servem de
## cobertura, bloqueiam projéteis e entram no fade anti-oclusão da câmera.
## Os footprints retornados alimentam o spawner para monstros não nascerem
## dentro dos props. Materiais/meshes são compartilhados por tipo; só os
## poucos materiais de hazard mudam de cor durante telegraphs.

signal hazard_triggered(hazard_id: String)

const ARENA_LIMIT := 64.0
const CONDUIT_CYCLE := 7.0
const CONDUIT_TELEGRAPH_START := 4.9
const CONDUIT_DISCHARGE_START := 6.1
const CONDUIT_DISCHARGE_END := 6.55
const COMPASS_BEAT := 2.4

var terrain: Dictionary = {}
var hazard_id: String = ""
var solid_footprints: Array[Rect2] = []
var prop_count: int = 0
var hazard_zone_count: int = 0
var player_in_hazard: bool = false
var player_in_benefit: bool = false
## Modificador Hazards Intensos (item 16): escala dano/lentidão do hazard
## contra o jogador (benefícios e dano ao boss/monstros ficam iguais).
var hazard_intensity: float = 1.0

var _player: Node3D
var _run_manager: Node
var _elapsed: float = 0.0
var _effect_tick: float = 0.0
var _objective_tick: float = 0.0
var _dev_force_timer: float = 0.0
var _conduit_was_discharging: bool = false
var _status_text: String = ""
var _zones: Array[Dictionary] = []
var _segments: Array[Dictionary] = []
var _hazard_visuals: Array[MeshInstance3D] = []
var _hazard_labels: Array[Label3D] = []
var _materials: Dictionary = {}
var _meshes: Dictionary = {}


func setup(terrain_config: Dictionary, player: Node3D) -> void:
	terrain = terrain_config.duplicate(true)
	_player = player
	hazard_id = str(terrain.get("hazard_id", ""))
	name = "TerrainIdentity"
	add_to_group("terrain_identity")
	_build_materials()
	match str(terrain.get("id", "")):
		"floresta_1":
			_build_forest_one()
		"floresta_2":
			_build_forest_two()
		"floresta_3":
			_build_forest_three()
		"floresta_4":
			_build_forest_four()
		_:
			_build_forest_one()
	_refresh_visual_state(true)
	_update_status_text()


func set_hazard_intensity(value: float) -> void:
	hazard_intensity = clampf(value, 0.6, 1.8)


func set_run_manager(manager: Node) -> void:
	_run_manager = manager


func reset_run() -> void:
	_elapsed = 0.0
	_effect_tick = 0.0
	_objective_tick = 0.0
	_dev_force_timer = 0.0
	_conduit_was_discharging = false
	player_in_hazard = false
	player_in_benefit = false
	_clear_player_modifiers()
	_refresh_visual_state(true)
	_update_status_text()


func _exit_tree() -> void:
	_clear_player_modifiers()


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var phase := _phase_name()
	if phase in ["defeated", "victory"]:
		_clear_player_modifiers()
		player_in_hazard = false
		player_in_benefit = false
		_update_status_text()
		return
	_elapsed += delta
	_dev_force_timer = maxf(0.0, _dev_force_timer - delta)
	_effect_tick -= delta
	_objective_tick -= delta
	_clear_player_modifiers()
	player_in_hazard = false
	player_in_benefit = false

	match hazard_id:
		"slime_puddles":
			_update_slime_puddles(delta)
		"electric_conduits":
			_update_conduits(delta)
		"compass_circles":
			_update_compass(delta)
		"eclipse_bands":
			_update_eclipse(delta)

	_refresh_visual_state(false)
	_update_status_text()


func status_text() -> String:
	return _status_text


func hazard_state() -> Dictionary:
	return {
		"hazard_id": hazard_id,
		"player_in_hazard": player_in_hazard,
		"player_in_benefit": player_in_benefit,
		"elapsed": _elapsed,
		"conduit_phase": _conduit_phase(),
		"prop_count": prop_count,
		"hazard_zone_count": hazard_zone_count,
		"status": _status_text,
	}


## DevMode: força o próximo pulso/efeito sem teleportar o jogador.
func dev_trigger_hazard() -> bool:
	if hazard_id == "electric_conduits":
		_elapsed = floorf(_elapsed / CONDUIT_CYCLE) * CONDUIT_CYCLE + CONDUIT_TELEGRAPH_START
		_conduit_was_discharging = false
	else:
		_dev_force_timer = 3.0
	_refresh_visual_state(true)
	_update_status_text()
	return true


# --------------------------------------------------------------- hazards

func _update_slime_puddles(delta: float) -> void:
	var forced := _dev_force_timer > 0.0
	player_in_hazard = forced or _player_in_discs("puddle")
	if player_in_hazard and _player.global_position.y < 1.25:
		_player.set("environment_speed_multiplier", clampf(1.0 - 0.28 * hazard_intensity, 0.45, 1.0))
		_note_hazard_seconds(delta)
	if _effect_tick > 0.0:
		return
	_effect_tick = 0.25
	for enemy in _alive_enemies():
		if _point_in_discs(enemy.global_position, "puddle"):
			enemy.call("apply_slow", 0.35, 0.38)
	var boss := _active_boss()
	if boss != null and _point_in_discs(boss.global_position, "puddle"):
		_damage_boss(boss, 8.0, boss.global_position)


func _update_conduits(_delta: float) -> void:
	var phase := _conduit_phase()
	player_in_hazard = phase != "safe" and _player_near_segment(1.7)
	if phase == "discharge" and not _conduit_was_discharging:
		_conduit_was_discharging = true
		hazard_triggered.emit(hazard_id)
		_discharge_conduits()
	elif phase != "discharge":
		_conduit_was_discharging = false


func _discharge_conduits() -> void:
	if _player_near_segment(1.7) and _player.global_position.y < 2.25 and _player.has_method("take_damage"):
		_player.call("take_damage", 10.0 * hazard_intensity, _player.global_position + Vector3.DOWN)
		player_in_hazard = true
	for enemy in _alive_enemies():
		if _point_near_segment(enemy.global_position, 1.7):
			enemy.call("take_damage", 55.0, enemy.global_position)
	var boss := _active_boss()
	if boss != null and _point_near_segment(boss.global_position, 2.2):
		_damage_boss(boss, 30.0, boss.global_position)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "boss_attack", 1.35)


func _update_compass(delta: float) -> void:
	var forced := _dev_force_timer > 0.0
	player_in_benefit = forced or _player_in_discs("compass")
	if not player_in_benefit:
		return
	var on_beat := fmod(_elapsed, COMPASS_BEAT) < COMPASS_BEAT * 0.5
	var weapon := _player.get_node_or_null("Weapon")
	if weapon != null:
		weapon.set("environment_damage_multiplier", 1.18 if on_beat else 1.08)
		weapon.set("environment_cooldown_multiplier", 0.85 if on_beat else 0.94)
	_note_hazard_seconds(delta)


func _update_eclipse(delta: float) -> void:
	var forced := _dev_force_timer > 0.0
	var in_light := _player_in_discs("light")
	var in_shadow := forced or _point_in_strips(_player.global_position)
	player_in_benefit = in_light
	player_in_hazard = in_shadow and not in_light
	if in_light:
		_player.set("environment_speed_multiplier", 1.12)
		_note_hazard_seconds(delta)
	elif in_shadow and _player.global_position.y < 1.25:
		_player.set("environment_speed_multiplier", clampf(1.0 - 0.18 * hazard_intensity, 0.55, 1.0))
		_note_hazard_seconds(delta)
	if _effect_tick > 0.0:
		return
	_effect_tick = 0.25
	for enemy in _alive_enemies():
		if _point_in_strips(enemy.global_position) and not _point_in_discs(enemy.global_position, "light"):
			enemy.call("apply_slow", 0.25, 0.38)
	var boss := _active_boss()
	if boss != null and _point_in_strips(boss.global_position) and not _point_in_discs(boss.global_position, "light"):
		_damage_boss(boss, 10.0, boss.global_position)


func _note_hazard_seconds(delta: float) -> void:
	if _run_manager != null and _run_manager.has_method("note_hazard_seconds"):
		_run_manager.call("note_hazard_seconds", delta)
	if _objective_tick <= 0.0:
		_objective_tick = 0.5
		if _run_manager != null and _run_manager.has_signal("stats_changed"):
			_run_manager.emit_signal("stats_changed")


func _damage_boss(boss: Node, amount: float, hit_pos: Vector3) -> void:
	# Nunca acerta durante o respiro da transição: o boss está congelado e
	# sem hurtbox ativa de propósito.
	if _phase_name() != "boss" or boss == null or not is_instance_valid(boss):
		return
	if boss.has_method("take_damage"):
		boss.call("take_damage", amount, hit_pos, null)


func _active_boss() -> Node:
	if _phase_name() != "boss":
		return null
	var boss := get_tree().get_first_node_in_group("boss")
	if boss == null or not is_instance_valid(boss):
		return null
	var scene := get_tree().current_scene
	if scene != null and not scene.is_ancestor_of(boss):
		return null
	return boss


func _alive_enemies() -> Array:
	if _run_manager != null and _run_manager.has_method("alive_enemies"):
		return _run_manager.call("alive_enemies")
	return []


func _phase_name() -> String:
	if _run_manager != null and _run_manager.has_method("phase_name"):
		return str(_run_manager.call("phase_name"))
	return "preparation"


func _clear_player_modifiers() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_player.set("environment_speed_multiplier", 1.0)
	var weapon := _player.get_node_or_null("Weapon")
	if weapon != null:
		weapon.set("environment_damage_multiplier", 1.0)
		weapon.set("environment_cooldown_multiplier", 1.0)


func _conduit_phase() -> String:
	var t := fmod(_elapsed, CONDUIT_CYCLE)
	if t >= CONDUIT_DISCHARGE_START and t < CONDUIT_DISCHARGE_END:
		return "discharge"
	if t >= CONDUIT_TELEGRAPH_START and t < CONDUIT_DISCHARGE_START:
		return "telegraph"
	return "safe"


func _update_status_text() -> void:
	var name := str(terrain.get("hazard_name", "Terreno"))
	match hazard_id:
		"slime_puddles":
			_status_text = "◆ %s: poças ↓ velocidade (você e monstros)%s" % [name, " — VOCÊ ESTÁ NA GELEIA" if player_in_hazard else ""]
		"electric_conduits":
			var phase := _conduit_phase()
			var state := "seguro"
			if phase == "telegraph":
				state = "⚠ DESCARGA EM BREVE — saia da linha"
			elif phase == "discharge":
				state = "⚡ DESCARREGANDO"
			_status_text = "◆ %s: %s" % [name, state]
		"compass_circles":
			var on_beat := fmod(_elapsed, COMPASS_BEAT) < COMPASS_BEAT * 0.5
			_status_text = "◆ %s: %s" % [name, "♪ NO COMPASSO: +18% dano/cadência" if player_in_benefit and on_beat else ("♪ círculo ativo: +8% dano" if player_in_benefit else "fique num círculo para buff de dano/cadência")]
		"eclipse_bands":
			_status_text = "◆ %s: %s" % [name, "☀ LUZ: +12% velocidade" if player_in_benefit else ("☾ SOMBRA: ↓ velocidade" if player_in_hazard else "sombra desacelera; luz acelera")]
		_:
			_status_text = "◆ %s" % name


# ------------------------------------------------------------ geometria

func _player_in_discs(kind: String) -> bool:
	return _player != null and _point_in_discs(_player.global_position, kind)


func _point_in_discs(point: Vector3, kind: String) -> bool:
	for zone in _zones:
		if str(zone.get("kind", "")) != kind:
			continue
		var center: Vector3 = zone.get("center", Vector3.ZERO)
		var radius := float(zone.get("radius", 0.0))
		if Vector2(point.x - center.x, point.z - center.z).length_squared() <= radius * radius:
			return true
	return false


func _point_in_strips(point: Vector3) -> bool:
	for zone in _zones:
		if str(zone.get("kind", "")) != "shadow":
			continue
		var center: Vector3 = zone.get("center", Vector3.ZERO)
		var size: Vector2 = zone.get("size", Vector2.ZERO)
		var angle := float(zone.get("angle", 0.0))
		var local := Vector2(point.x - center.x, point.z - center.z).rotated(-angle)
		if absf(local.x) <= size.x * 0.5 and absf(local.y) <= size.y * 0.5:
			return true
	return false


func _player_near_segment(distance: float) -> bool:
	return _player != null and _point_near_segment(_player.global_position, distance)


func _point_near_segment(point: Vector3, distance: float) -> bool:
	var p := Vector2(point.x, point.z)
	for segment in _segments:
		var a3: Vector3 = segment.get("a", Vector3.ZERO)
		var b3: Vector3 = segment.get("b", Vector3.ZERO)
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var t := 0.0
		if ab.length_squared() > 0.001:
			t = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if p.distance_to(a + ab * t) <= distance:
			return true
	return false


# --------------------------------------------------------------- layouts

func _build_forest_one() -> void:
	for pos in [Vector3(-34, 0, -34), Vector3(34, 0, -34), Vector3(-38, 0, 8), Vector3(38, 0, 10), Vector3(-28, 0, 42), Vector3(30, 0, 44), Vector3(0, 0, -50)]:
		_add_mushroom(pos, 1.0)
	for pos in [Vector3(-48, 0, -12), Vector3(48, 0, -16), Vector3(-46, 0, 34), Vector3(46, 0, 36)]:
		_add_trunk(pos)
	for center in [Vector3(-18, 0, -6), Vector3(18, 0, -8), Vector3(-24, 0, 28), Vector3(24, 0, 30), Vector3(0, 0, -38)]:
		_add_disc_zone("puddle", center, 4.4, "GELEIA ↓", _mat("puddle"))


func _build_forest_two() -> void:
	for pos in [Vector3(-36, 0, -36), Vector3(36, 0, -36), Vector3(-42, 0, 4), Vector3(42, 0, 6), Vector3(-30, 0, 44), Vector3(32, 0, 44)]:
		_add_crystal(pos, _mat("steel_crystal"), 5.2)
	for pos in [Vector3(-44, 0, -24), Vector3(44, 0, -24), Vector3(-44, 0, 24), Vector3(44, 0, 24)]:
		_add_plate(pos)
	var pairs := [
		[Vector3(-28, 0, -18), Vector3(28, 0, -18)],
		[Vector3(-28, 0, 12), Vector3(28, 0, 12)],
		[Vector3(-28, 0, -34), Vector3(-28, 0, 34)],
		[Vector3(28, 0, -34), Vector3(28, 0, 34)],
	]
	for pair in pairs:
		_add_conduit(pair[0], pair[1])


func _build_forest_three() -> void:
	for i in range(8):
		var angle := TAU * float(i) / 8.0 + PI / 8.0
		_add_pillar(Vector3(cos(angle) * 40.0, 0, sin(angle) * 40.0))
	for i in range(4):
		var angle := TAU * float(i) / 4.0 + PI / 4.0
		_add_curtain(Vector3(cos(angle) * 47.0, 0, sin(angle) * 47.0), -angle)
	for center in [Vector3(-18, 0, -8), Vector3(18, 0, -8), Vector3(0, 0, 30)]:
		_add_disc_zone("compass", center, 3.6, "♪ COMPASSO +DANO", _mat("compass"))


func _build_forest_four() -> void:
	for i in range(6):
		var angle := TAU * float(i) / 6.0 + PI / 6.0
		_add_obelisk(Vector3(cos(angle) * 42.0, 0, sin(angle) * 42.0), -angle)
	for pos in [Vector3(-34, 0, -34), Vector3(34, 0, -34), Vector3(-34, 0, 34), Vector3(34, 0, 34)]:
		_add_crystal(pos, _mat("amber_crystal"), 4.2)
	_add_shadow_strip(Vector3(-18, 0, 0), Vector2(54, 7), 0.62)
	_add_shadow_strip(Vector3(18, 0, -6), Vector2(54, 7), -0.62)
	_add_shadow_strip(Vector3(0, 0, 36), Vector2(58, 7), 0.0)
	for center in [Vector3(-30, 0, -30), Vector3(30, 0, -30), Vector3(-30, 0, 30), Vector3(30, 0, 30)]:
		_add_disc_zone("light", center, 4.0, "☀ LUZ ↑", _mat("light_pool"))


# ----------------------------------------------------------------- props

func _add_mushroom(pos: Vector3, scale_factor: float) -> void:
	var body := _solid_body("TerrainProp_Mushroom", pos, 1.55 * scale_factor)
	_add_mesh(body, _mesh("mushroom_stem"), _mat("stem"), Vector3(0, 1.15, 0) * scale_factor, Vector3.ONE * scale_factor)
	_add_mesh(body, _mesh("mushroom_cap"), _mat("mushroom_cap"), Vector3(0, 2.55, 0) * scale_factor, Vector3(1, 0.48, 1) * scale_factor)
	_add_collision(body, _shape_cylinder(1.25 * scale_factor, 3.1 * scale_factor), Vector3(0, 1.55, 0) * scale_factor)


func _add_trunk(pos: Vector3) -> void:
	var body := _solid_body("TerrainProp_Trunk", pos, 1.7)
	var trunk := _add_mesh(body, _mesh("trunk"), _mat("bark"), Vector3(0, 2.6, 0), Vector3.ONE)
	trunk.rotation.z = 0.08
	_add_mesh(body, _mesh("canopy"), _mat("canopy"), Vector3(0, 5.6, 0), Vector3(1, 0.72, 1))
	_add_collision(body, _shape_cylinder(1.25, 5.2), Vector3(0, 2.6, 0))


func _add_crystal(pos: Vector3, material: Material, height: float) -> void:
	var body := _solid_body("TerrainProp_Crystal", pos, 1.65)
	var crystal := _add_mesh(body, _mesh("crystal"), material, Vector3(0, height * 0.5, 0), Vector3(1, height / 4.0, 1))
	crystal.rotation.z = 0.10
	_add_collision(body, _shape_cylinder(1.15, height), Vector3(0, height * 0.5, 0))


func _add_plate(pos: Vector3) -> void:
	var body := _solid_body("TerrainProp_Plate", pos, 2.8)
	_add_mesh(body, _mesh("plate"), _mat("steel_plate"), Vector3(0, 1.7, 0), Vector3.ONE)
	_add_mesh(body, _mesh("plate_stripe"), _mat("conduit_safe"), Vector3(0, 3.05, 0), Vector3.ONE)
	_add_collision(body, _shape_box(Vector3(5.2, 3.4, 1.1)), Vector3(0, 1.7, 0))


func _add_pillar(pos: Vector3) -> void:
	var body := _solid_body("TerrainProp_StagePillar", pos, 1.8)
	_add_mesh(body, _mesh("pillar"), _mat("stage_stone"), Vector3(0, 3.6, 0), Vector3.ONE)
	_add_mesh(body, _mesh("pillar_cap"), _mat("stage_gold"), Vector3(0, 7.45, 0), Vector3.ONE)
	_add_collision(body, _shape_cylinder(1.35, 7.2), Vector3(0, 3.6, 0))


func _add_curtain(pos: Vector3, angle: float) -> void:
	# Cortina é só leitura visual: não bloqueia movimento nem projéteis.
	var curtain := MeshInstance3D.new()
	curtain.name = "TerrainProp_Curtain"
	curtain.mesh = _mesh("curtain")
	curtain.material_override = _mat("curtain")
	curtain.position = pos + Vector3(0, 4.2, 0)
	curtain.rotation.y = angle
	curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(curtain)
	prop_count += 1


func _add_obelisk(pos: Vector3, angle: float) -> void:
	var body := _solid_body("TerrainProp_Obelisk", pos, 1.9)
	body.rotation.y = angle
	_add_mesh(body, _mesh("obelisk"), _mat("eclipse_stone"), Vector3(0, 4.0, 0), Vector3.ONE)
	_add_mesh(body, _mesh("obelisk_eye"), _mat("amber_crystal"), Vector3(0, 6.4, 0), Vector3.ONE)
	_add_collision(body, _shape_box(Vector3(2.4, 8.0, 2.4)), Vector3(0, 4.0, 0))


func _solid_body(body_name: String, pos: Vector3, footprint_radius: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = Vector3(clampf(pos.x, -ARENA_LIMIT, ARENA_LIMIT), pos.y, clampf(pos.z, -ARENA_LIMIT, ARENA_LIMIT))
	body.add_to_group("terrain_prop")
	add_child(body)
	prop_count += 1
	solid_footprints.append(Rect2(
		body.position.x - footprint_radius,
		body.position.z - footprint_radius,
		footprint_radius * 2.0,
		footprint_radius * 2.0
	))
	return body


func _add_mesh(parent: Node, mesh: Mesh, material: Material, pos: Vector3, mesh_scale: Vector3) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = material
	inst.position = pos
	inst.scale = mesh_scale
	parent.add_child(inst)
	return inst


func _add_collision(parent: Node, shape: Shape3D, pos: Vector3) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = pos
	parent.add_child(collision)


func _shape_cylinder(radius: float, height: float) -> CylinderShape3D:
	var key := "cyl_%.2f_%.2f" % [radius, height]
	if not _meshes.has(key):
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		_meshes[key] = shape
	return _meshes[key]


func _shape_box(size: Vector3) -> BoxShape3D:
	var key := "box_%s" % str(size)
	if not _meshes.has(key):
		var shape := BoxShape3D.new()
		shape.size = size
		_meshes[key] = shape
	return _meshes[key]


# ------------------------------------------------------------- zonas/fios

func _add_disc_zone(kind: String, center: Vector3, radius: float, label_text: String, material: Material) -> void:
	_zones.append({"kind": kind, "center": center, "radius": radius})
	hazard_zone_count += 1
	var disc := MeshInstance3D.new()
	disc.name = "TerrainTelegraph_" + kind
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.07
	mesh.radial_segments = 40
	disc.mesh = mesh
	disc.material_override = material
	disc.position = center + Vector3(0, 0.055, 0)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	_hazard_visuals.append(disc)

	var ring := MeshInstance3D.new()
	ring.name = "TerrainTelegraphRing_" + kind
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.14
	torus.outer_radius = radius + 0.08
	torus.rings = 48
	torus.ring_segments = 6
	ring.mesh = torus
	ring.material_override = material
	ring.position = center + Vector3(0, 0.12, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	_hazard_visuals.append(ring)
	_add_zone_label(center + Vector3(0, 0.65, -radius - 0.4), label_text)


func _add_shadow_strip(center: Vector3, size: Vector2, angle: float) -> void:
	_zones.append({"kind": "shadow", "center": center, "size": size, "angle": angle})
	hazard_zone_count += 1
	var strip := MeshInstance3D.new()
	strip.name = "TerrainTelegraph_shadow"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, 0.06, size.y)
	strip.mesh = mesh
	strip.material_override = _mat("shadow")
	strip.position = center + Vector3(0, 0.045, 0)
	strip.rotation.y = -angle
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)
	_hazard_visuals.append(strip)
	_add_zone_label(center + Vector3(0, 0.65, 0), "☾ SOMBRA ↓")


func _add_conduit(a: Vector3, b: Vector3) -> void:
	_segments.append({"a": a, "b": b})
	hazard_zone_count += 1
	for endpoint in [a, b]:
		var post := _solid_body("TerrainProp_ConduitPost", endpoint, 0.85)
		_add_mesh(post, _mesh("conduit_post"), _mat("steel_plate"), Vector3(0, 0.85, 0), Vector3.ONE)
		_add_mesh(post, _mesh("conduit_tip"), _mat("conduit_safe"), Vector3(0, 1.85, 0), Vector3.ONE)
		_add_collision(post, _shape_cylinder(0.55, 1.7), Vector3(0, 0.85, 0))
	var line := MeshInstance3D.new()
	line.name = "TerrainTelegraph_conduit"
	var length := a.distance_to(b)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(length, 0.08, 0.34)
	line.mesh = mesh
	line.material_override = _mat("conduit_safe")
	line.position = (a + b) * 0.5 + Vector3(0, 0.10, 0)
	line.rotation.y = -atan2(b.z - a.z, b.x - a.x)
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	_hazard_visuals.append(line)
	_add_zone_label((a + b) * 0.5 + Vector3(0, 0.7, 0), "⚡ CONDUÍTE")


func _add_zone_label(pos: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.name = "TerrainHazardLabel"
	label.text = text
	label.position = pos
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.008
	label.font_size = 42
	label.outline_size = 10
	label.modulate = Color.WHITE
	label.outline_modulate = Color(0, 0, 0, 0.9)
	add_child(label)
	_hazard_labels.append(label)


func _refresh_visual_state(_force: bool) -> void:
	var high_contrast := false
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_method("get_bool"):
		high_contrast = bool(settings.call("get_bool", "high_contrast_telegraphs"))
	var danger := Color(1.0, 0.86, 0.05, 0.92) if high_contrast else Color(1.0, 0.30, 0.16, 0.88)
	var safe := Color(0.05, 0.95, 1.0, 0.82) if high_contrast else Color(0.35, 0.95, 0.72, 0.72)
	match hazard_id:
		"slime_puddles":
			_set_material_color("puddle", Color(0.15, 0.95, 0.35, 0.48) if not high_contrast else Color(1.0, 0.86, 0.05, 0.58))
		"electric_conduits":
			var phase := _conduit_phase()
			var color := Color(0.25, 0.75, 1.0, 0.55)
			if phase == "telegraph":
				var pulse := 0.65 + 0.35 * sin(_elapsed * 18.0)
				color = Color(danger.r, danger.g, danger.b, 0.55 + 0.35 * pulse)
			elif phase == "discharge":
				color = Color(safe.r, safe.g, safe.b, 0.98) if high_contrast else Color(0.65, 0.95, 1.0, 0.98)
			_set_material_color("conduit_safe", color)
		"compass_circles":
			var on_beat := fmod(_elapsed, COMPASS_BEAT) < COMPASS_BEAT * 0.5
			_set_material_color("compass", safe if on_beat else Color(0.95, 0.42, 0.78, 0.58))
		"eclipse_bands":
			_set_material_color("shadow", Color(0.02, 0.02, 0.08, 0.62) if not high_contrast else Color(0.10, 0.05, 0.28, 0.72))
			_set_material_color("light_pool", safe if high_contrast else Color(1.0, 0.68, 0.22, 0.62))
	for label in _hazard_labels:
		label.modulate = Color(1.0, 0.92, 0.25) if high_contrast else Color.WHITE


func _set_material_color(key: String, color: Color) -> void:
	var material := _materials.get(key) as StandardMaterial3D
	if material == null:
		return
	material.albedo_color = color
	if material.emission_enabled:
		material.emission = Color(color.r, color.g, color.b)


# --------------------------------------------------------- meshes/materiais

func _mat(key: String) -> Material:
	return _materials.get(key)


func _mesh(key: String) -> Mesh:
	if _meshes.has(key):
		return _meshes[key]
	var mesh: Mesh
	match key:
		"mushroom_stem":
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.55; cyl.bottom_radius = 0.78; cyl.height = 2.3; cyl.radial_segments = 12; mesh = cyl
		"mushroom_cap":
			var sphere := SphereMesh.new(); sphere.radius = 1.75; sphere.height = 3.5; sphere.radial_segments = 20; sphere.rings = 10; mesh = sphere
		"trunk":
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.72; cyl.bottom_radius = 1.05; cyl.height = 5.2; cyl.radial_segments = 12; mesh = cyl
		"canopy":
			var sphere := SphereMesh.new(); sphere.radius = 2.35; sphere.height = 4.7; sphere.radial_segments = 18; sphere.rings = 9; mesh = sphere
		"crystal":
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.0; cyl.bottom_radius = 1.15; cyl.height = 4.0; cyl.radial_segments = 6; mesh = cyl
		"plate":
			var box := BoxMesh.new(); box.size = Vector3(5.2, 3.4, 1.1); mesh = box
		"plate_stripe":
			var box := BoxMesh.new(); box.size = Vector3(5.3, 0.28, 1.18); mesh = box
		"conduit_post":
			var cyl := CylinderMesh.new(); cyl.top_radius = 0.38; cyl.bottom_radius = 0.55; cyl.height = 1.7; cyl.radial_segments = 10; mesh = cyl
		"conduit_tip":
			var sphere := SphereMesh.new(); sphere.radius = 0.42; sphere.height = 0.84; sphere.radial_segments = 12; sphere.rings = 6; mesh = sphere
		"pillar":
			var cyl := CylinderMesh.new(); cyl.top_radius = 1.05; cyl.bottom_radius = 1.30; cyl.height = 7.2; cyl.radial_segments = 14; mesh = cyl
		"pillar_cap":
			var box := BoxMesh.new(); box.size = Vector3(3.0, 0.55, 3.0); mesh = box
		"curtain":
			var box := BoxMesh.new(); box.size = Vector3(11.0, 8.4, 0.16); mesh = box
		"obelisk":
			var prism := PrismMesh.new(); prism.size = Vector3(2.4, 8.0, 2.4); mesh = prism
		"obelisk_eye":
			var sphere := SphereMesh.new(); sphere.radius = 0.62; sphere.height = 1.24; sphere.radial_segments = 16; sphere.rings = 8; mesh = sphere
		_:
			var box := BoxMesh.new(); box.size = Vector3.ONE; mesh = box
	_meshes[key] = mesh
	return mesh


func _build_materials() -> void:
	_materials = {
		"stem": _make_material(Color(0.86, 0.78, 0.58), 0.0, 0.75),
		"mushroom_cap": _make_material(Color(0.16, 0.72, 0.34), 0.0, 0.55, 0.45),
		"bark": _make_material(Color(0.32, 0.20, 0.12), 0.0, 0.9),
		"canopy": _make_material(Color(0.10, 0.42, 0.20), 0.0, 0.85),
		"steel_crystal": _make_material(Color(0.30, 0.62, 0.95), 0.75, 0.28, 0.9),
		"amber_crystal": _make_material(Color(1.0, 0.58, 0.16), 0.25, 0.35, 1.25),
		"steel_plate": _make_material(Color(0.20, 0.30, 0.44), 0.82, 0.38),
		"stage_stone": _make_material(Color(0.42, 0.34, 0.58), 0.15, 0.62),
		"stage_gold": _make_material(Color(0.95, 0.72, 0.28), 0.72, 0.34, 0.55),
		"curtain": _make_material(Color(0.58, 0.18, 0.55, 0.42), 0.0, 0.8),
		"eclipse_stone": _make_material(Color(0.16, 0.13, 0.24), 0.35, 0.58),
		"puddle": _make_material(Color(0.15, 0.95, 0.35, 0.48), 0.0, 0.35, 0.8),
		"conduit_safe": _make_material(Color(0.25, 0.75, 1.0, 0.55), 0.2, 0.3, 1.4),
		"compass": _make_material(Color(0.95, 0.42, 0.78, 0.58), 0.0, 0.4, 1.1),
		"shadow": _make_material(Color(0.02, 0.02, 0.08, 0.62), 0.0, 1.0),
		"light_pool": _make_material(Color(1.0, 0.68, 0.22, 0.62), 0.0, 0.4, 1.2),
	}
	for key in ["curtain", "puddle", "conduit_safe", "compass", "shadow", "light_pool"]:
		var material := _materials[key] as StandardMaterial3D
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = false


func _make_material(color: Color, metallic: float, roughness: float, emission_energy: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = Color(color.r, color.g, color.b)
		material.emission_energy_multiplier = emission_energy
	return material
