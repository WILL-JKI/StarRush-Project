extends Node3D
class_name XpGem

## Gema de XP coletável com magnetismo. Movimento manual e pool no
## RunManager; valor maior = gema maior e mais quente (verde -> ciano -> ouro).

signal collected(gem: XpGem)

static var _shared_mesh: Mesh
static var _shared_materials: Dictionary = {}

var value: int = 1
var active: bool = false

var _player: Node3D
var _velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _mesh_inst: MeshInstance3D
var _magnet_radius: float = 7.5
var _collect_radius: float = 1.45


func _ready() -> void:
	add_to_group("xp_gem")
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = _get_shared_mesh()
	_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_inst)
	visible = false
	set_physics_process(false)


func configure(gem_value: int, spawn_pos: Vector3, player: Node3D, magnet_radius: float = 7.5) -> void:
	value = maxi(1, gem_value)
	_player = player
	_magnet_radius = magnet_radius
	_age = 0.0
	_velocity = Vector3(randf_range(-1.2, 1.2), randf_range(2.0, 3.2), randf_range(-1.2, 1.2))
	global_position = Vector3(spawn_pos.x, 0.65, spawn_pos.z)
	active = true
	visible = true
	set_physics_process(true)
	_refresh_visual()


func set_magnet_radius(radius: float) -> void:
	_magnet_radius = maxf(0.0, radius)


func add_value(extra: int) -> void:
	value += maxi(0, extra)
	_refresh_visual()


func deactivate() -> void:
	active = false
	visible = false
	set_physics_process(false)
	if is_inside_tree():
		global_position = Vector3(0.0, -50.0, 0.0)


func _physics_process(delta: float) -> void:
	if not active:
		return
	_age += delta
	rotation.y += delta * 3.2
	if _player == null or not is_instance_valid(_player):
		return
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)
	var to_player := target - global_position
	var dist := to_player.length()
	if dist <= _collect_radius and _age > 0.15:
		active = false
		collected.emit(self)
		deactivate()
		return
	if dist <= _magnet_radius:
		var pull := lerpf(26.0, 7.0, clampf(dist / _magnet_radius, 0.0, 1.0))
		_velocity = _velocity.move_toward(to_player.normalized() * pull, delta * 55.0)
	else:
		_velocity.y -= 14.0 * delta
		_velocity.x = move_toward(_velocity.x, 0.0, delta * 6.0)
		_velocity.z = move_toward(_velocity.z, 0.0, delta * 6.0)
	global_position += _velocity * delta
	if global_position.y < 0.55:
		global_position.y = 0.55 + sin(_age * 4.0) * 0.08
		_velocity.y = maxf(_velocity.y, 0.0)
	global_position.x = clampf(global_position.x, -67.0, 67.0)
	global_position.z = clampf(global_position.z, -67.0, 67.0)


func _refresh_visual() -> void:
	var tier := 0
	if value >= 10:
		tier = 2
	elif value >= 4:
		tier = 1
	var colors := [Color(0.35, 0.95, 0.45), Color(0.30, 0.85, 1.0), Color(1.0, 0.80, 0.25)]
	var color: Color = colors[tier]
	if not _shared_materials.has(tier):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 2.4
		mat.roughness = 0.2
		_shared_materials[tier] = mat
	_mesh_inst.material_override = _shared_materials[tier]
	var s := 0.75 + minf(0.9, float(value) * 0.06)
	_mesh_inst.scale = Vector3(s, s * 1.45, s)


static func _get_shared_mesh() -> Mesh:
	if _shared_mesh != null:
		return _shared_mesh
	var prism := PrismMesh.new()
	prism.size = Vector3(0.42, 0.62, 0.42)
	_shared_mesh = prism
	return _shared_mesh
