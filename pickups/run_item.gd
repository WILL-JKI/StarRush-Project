extends Node3D
class_name RunItem

## Item consumível temporário da run. Cai de elites/eventos e, raramente, de
## monstros comuns; é coletado por proximidade e o efeito é aplicado pelo
## RunManager. Não persiste além da run (moedas viram bônus do resultado).

signal collected(item: RunItem)

const ITEMS := {
	"heal": {"name": "Coração", "symbol": "+", "color": Color(1.0, 0.30, 0.42)},
	"magnet": {"name": "Ímã de XP", "symbol": "XP", "color": Color(0.30, 0.85, 1.0)},
	"nova": {"name": "Nova", "symbol": "*", "color": Color(1.0, 0.62, 0.20)},
	"shield": {"name": "Escudo", "symbol": "◈", "color": Color(0.45, 0.75, 1.0)},
	"freeze": {"name": "Relógio", "symbol": "◷", "color": Color(0.70, 0.95, 1.0)},
	"coins": {"name": "Moedas", "symbol": "$", "color": Color(1.0, 0.82, 0.25)},
}

var item_id: String = "heal"
var active: bool = false

var _player: Node3D
var _age: float = 0.0
var _lifetime: float = 45.0
var _visual: Node3D
var _label: Label3D

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}


static func display_name(id: String) -> String:
	return str(ITEMS.get(id, {}).get("name", id))


func _ready() -> void:
	add_to_group("run_item")
	_visual = Node3D.new()
	add_child(_visual)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 72
	_label.pixel_size = 0.008
	_label.position = Vector3(0.0, 0.95, 0.0)
	_label.outline_size = 10
	_label.outline_modulate = Color(0.01, 0.02, 0.05, 0.95)
	add_child(_label)
	visible = false
	set_physics_process(false)


func configure(id: String, spawn_pos: Vector3, player: Node3D) -> void:
	item_id = id if ITEMS.has(id) else "heal"
	_player = player
	_age = 0.0
	global_position = Vector3(clampf(spawn_pos.x, -65.0, 65.0), 0.75, clampf(spawn_pos.z, -65.0, 65.0))
	active = true
	visible = true
	set_physics_process(true)
	_rebuild_visual()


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
	rotation.y += delta * 2.4
	_visual.position.y = sin(_age * 3.6) * 0.14
	# Pisca nos últimos 5s para avisar que vai sumir.
	visible = _age < _lifetime - 5.0 or int(_age * 6.0) % 2 == 0
	if _age >= _lifetime:
		deactivate()
		return
	if _player == null or not is_instance_valid(_player):
		return
	var flat := Vector2(global_position.x - _player.global_position.x, global_position.z - _player.global_position.z)
	if flat.length() <= 1.65 and _age > 0.25:
		active = false
		collected.emit(self)
		deactivate()


func _rebuild_visual() -> void:
	for child in _visual.get_children():
		child.queue_free()
	var cfg: Dictionary = ITEMS[item_id]
	var color: Color = cfg["color"]
	var mesh_key := "orb"
	match item_id:
		"heal":
			mesh_key = "heart"
		"magnet":
			mesh_key = "torus"
		"nova":
			mesh_key = "star"
		"shield":
			mesh_key = "shield"
		"freeze":
			mesh_key = "clock"
		"coins":
			mesh_key = "coin"
	var inst := MeshInstance3D.new()
	inst.mesh = _shared_mesh(mesh_key)
	inst.material_override = _shared_material(color)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if item_id == "coins":
		inst.rotation.x = PI * 0.5
	_visual.add_child(inst)
	# Anel no chão para o drop ser legível no meio da horda.
	var ring := MeshInstance3D.new()
	ring.mesh = _shared_mesh("ring")
	ring.material_override = _shared_material(Color(color.r, color.g, color.b, 0.70))
	ring.position.y = -0.62
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(ring)
	_label.text = str(cfg["symbol"])
	_label.modulate = color.lightened(0.35)


static func _shared_mesh(key: String) -> Mesh:
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var mesh: Mesh
	match key:
		"heart":
			var s := SphereMesh.new()
			s.radius = 0.42
			s.height = 0.78
			s.radial_segments = 12
			s.rings = 6
			mesh = s
		"torus":
			var t := TorusMesh.new()
			t.inner_radius = 0.24
			t.outer_radius = 0.46
			t.rings = 20
			t.ring_segments = 8
			mesh = t
		"star":
			var p := PrismMesh.new()
			p.size = Vector3(0.85, 0.85, 0.35)
			mesh = p
		"shield":
			var b := BoxMesh.new()
			b.size = Vector3(0.72, 0.92, 0.16)
			mesh = b
		"clock":
			var c := CylinderMesh.new()
			c.top_radius = 0.46
			c.bottom_radius = 0.46
			c.height = 0.16
			c.radial_segments = 20
			mesh = c
		"coin":
			var c2 := CylinderMesh.new()
			c2.top_radius = 0.42
			c2.bottom_radius = 0.42
			c2.height = 0.12
			c2.radial_segments = 20
			mesh = c2
		"ring":
			var t2 := TorusMesh.new()
			t2.inner_radius = 0.62
			t2.outer_radius = 0.78
			t2.rings = 28
			t2.ring_segments = 6
			mesh = t2
		_:
			var s2 := SphereMesh.new()
			s2.radius = 0.42
			s2.height = 0.84
			mesh = s2
	_shared_meshes[key] = mesh
	return mesh


static func _shared_material(color: Color) -> Material:
	var key := color.to_html()
	if _shared_materials.has(key):
		return _shared_materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.8
	mat.roughness = 0.25
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_materials[key] = mat
	return mat
