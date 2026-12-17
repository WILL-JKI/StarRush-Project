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

const ARCHETYPES := {
	"chaser": {
		"max_hp": 62.0, "speed": 3.7, "contact_damage": 8.0, "xp_value": 1,
		"radius": 0.78, "height": 0.85, "color": Color(0.10, 0.52, 0.18),
	},
	"swift": {
		"max_hp": 36.0, "speed": 5.8, "contact_damage": 6.0, "xp_value": 1,
		"radius": 0.55, "height": 1.05, "color": Color(0.04, 0.50, 0.72),
	},
	"tank": {
		"max_hp": 265.0, "speed": 2.15, "contact_damage": 16.0, "xp_value": 5,
		"radius": 1.28, "height": 1.65, "color": Color(0.42, 0.16, 0.72),
	},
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
}

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}
static var _shared_shapes: Dictionary = {}

var archetype: String = "chaser"
var pool_id: String = ""
var max_hp: float = 62.0
var current_hp: float = 62.0
var speed: float = 3.7
var contact_damage: float = 8.0
var xp_value: int = 1
var radius: float = 0.78
var active: bool = false
var dying: bool = false

var _player: Node3D
var _separation: Vector3 = Vector3.ZERO
var _contact_cooldown: float = 0.0
var _flash_timer: float = 0.0
var _death_timer: float = 0.0
var _bob_phase: float = 0.0
var _visual: Node3D
var _flash_shell: MeshInstance3D
var _hurtbox: Area3D
var _base_scale: Vector3 = Vector3.ONE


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
	accent: Color
) -> void:
	pool_id = pool_entry
	archetype = archetype_for_pool(pool_entry)
	var cfg: Dictionary = ARCHETYPES[archetype]
	max_hp = float(cfg["max_hp"]) * hp_multiplier
	current_hp = max_hp
	speed = float(cfg["speed"]) * speed_multiplier
	contact_damage = float(cfg["contact_damage"]) * damage_multiplier
	xp_value = int(cfg["xp_value"])
	radius = float(cfg["radius"])
	_player = player
	global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	_separation = Vector3.ZERO
	_contact_cooldown = 0.25
	_flash_timer = 0.0
	_death_timer = 0.0
	_bob_phase = randf() * TAU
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
	visible = false
	set_physics_process(false)
	if _hurtbox != null:
		_hurtbox.set_deferred("monitoring", false)
		_hurtbox.set_deferred("monitorable", false)
	global_position = Vector3(0.0, -50.0, 0.0)


func set_separation(value: Vector3) -> void:
	_separation = value


func take_damage(amount: float, hit_pos: Vector3 = Vector3.ZERO, _hit_segment: Node3D = null) -> void:
	if not active or dying or amount <= 0.0:
		return
	current_hp -= amount
	_flash_timer = 0.12
	if _flash_shell != null:
		_flash_shell.visible = true
	# Pequeno empurrão para o tiro "pesar" sem física.
	if hit_pos != Vector3.ZERO:
		var push := global_position - hit_pos
		push.y = 0.0
		if push.length_squared() > 0.001:
			global_position += push.normalized() * (0.22 if archetype != "tank" else 0.06)
	if current_hp <= 0.0:
		_die()


func _die() -> void:
	dying = true
	_death_timer = 0.22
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
		scale = Vector3.ONE * maxf(0.05, t)
		rotation.y += delta * 14.0
		if _death_timer <= 0.0:
			deactivate()
		return

	_contact_cooldown = maxf(0.0, _contact_cooldown - delta)
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and _flash_shell != null:
			_flash_shell.visible = false

	if _player == null or not is_instance_valid(_player):
		return
	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var move := Vector3.ZERO
	if dist > 0.05:
		move = to_player / dist * speed
	move += _separation
	# Não atravessa o jogador: para na borda de contato.
	if dist > radius + 0.55:
		global_position += move * delta
	else:
		global_position += _separation * delta * 0.6
	global_position.x = clampf(global_position.x, -66.0, 66.0)
	global_position.z = clampf(global_position.z, -66.0, 66.0)
	global_position.y = 0.0
	if dist > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), minf(1.0, delta * 8.0))

	_bob_phase += delta * (7.0 if archetype == "swift" else 4.5)
	if _visual != null:
		var bob := absf(sin(_bob_phase)) * (0.16 if archetype != "tank" else 0.05)
		_visual.position.y = bob
		var squash := 1.0 + sin(_bob_phase * 2.0) * (0.07 if archetype == "chaser" else 0.03)
		_visual.scale = Vector3(2.0 - squash, squash, 2.0 - squash) * _base_scale

	if _contact_cooldown <= 0.0 and dist <= radius + 0.85:
		_contact_cooldown = 0.9
		if _player.has_method("take_damage"):
			_player.call("take_damage", contact_damage, global_position)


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


func _rebuild_visual(cfg: Dictionary, accent: Color) -> void:
	for child in _visual.get_children():
		child.queue_free()
	var color: Color = cfg["color"]
	# Mistura leve com o destaque do terreno para o pool "pertencer" à fase.
	color = color.lerp(accent, 0.22)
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
		_:
			_add_mesh("chaser_body", color, Vector3(0, height * 0.5, 0))
			_add_mesh("chaser_spike", color.darkened(0.25), Vector3(0, height * 1.02, -0.1), Vector3(-0.35, 0, 0))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(-0.26, height * 0.62, 0.62))
			_add_mesh("eye", Color(0.05, 0.05, 0.10), Vector3(0.26, height * 0.62, 0.62))
	_flash_shell = _add_mesh("flash_" + archetype, Color(1, 1, 1, 0.55), Vector3(0, height * 0.52, 0))
	_flash_shell.visible = false
	var shape_node := _hurtbox.get_node("Shape") as CollisionShape3D
	shape_node.shape = _shared_shape(archetype, radius, height)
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
		"flash_chaser", "flash_swift", "flash_tank":
			var f := SphereMesh.new()
			var r := 0.86 if key == "flash_chaser" else (0.62 if key == "flash_swift" else 1.38)
			f.radius = r
			f.height = r * 1.7
			f.radial_segments = 10
			f.rings = 5
			mesh = f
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
