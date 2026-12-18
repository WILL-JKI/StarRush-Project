extends Node3D
class_name CommonItemPickup

## Pickup físico de item comum acumulável (etapa 30).
##
## Legível no meio da horda: orbe na cor do item + anel no chão + ícone e
## nome em Label3D (PT-fonte; o autoload de localização traduz o nome).
## Coleta por proximidade; o RunManager concede o stack ao RunBuild.
## `choice_group` > 0 marca uma escolha (elite/baú): coletar um desativa
## o outro do mesmo grupo. `source` registra a fonte controlada
## (elite/event/objective/chest/altar/horde/dev) para caps e resultado.

signal collected(pickup: CommonItemPickup)

const CatalogScript := preload("res://core/common_item_catalog.gd")

var item_id: String = ""
var source: String = ""
var choice_group: int = 0
var active: bool = false

var _player: Node3D
var _age: float = 0.0
var _lifetime: float = 60.0
var _visual: Node3D
var _icon_label: Label3D
var _name_label: Label3D

static var _shared_meshes: Dictionary = {}
static var _shared_materials: Dictionary = {}


func _ready() -> void:
	add_to_group("common_item_pickup")
	_visual = Node3D.new()
	add_child(_visual)
	_icon_label = _make_label(84, 1.05)
	_name_label = _make_label(44, 1.55)
	add_child(_icon_label)
	add_child(_name_label)
	visible = false
	set_physics_process(false)


func _make_label(font_size: int, height: float) -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = font_size
	label.pixel_size = 0.008
	label.position = Vector3(0.0, height, 0.0)
	label.outline_size = 10
	label.outline_modulate = Color(0.01, 0.02, 0.05, 0.95)
	return label


func configure(id: String, spawn_pos: Vector3, player: Node3D,
		p_source: String = "", p_choice_group: int = 0) -> bool:
	var item := CatalogScript.get_item(id)
	if item.is_empty():
		return false
	item_id = id
	source = p_source
	choice_group = p_choice_group
	_player = player
	_age = 0.0
	global_position = Vector3(
		clampf(spawn_pos.x, -65.0, 65.0), 0.85, clampf(spawn_pos.z, -65.0, 65.0))
	active = true
	visible = true
	set_physics_process(true)
	_rebuild_visual(item)
	return true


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
	rotation.y += delta * 2.0
	_visual.position.y = sin(_age * 3.2) * 0.13
	# Pisca nos últimos 6s para avisar que vai sumir.
	visible = _age < _lifetime - 6.0 or int(_age * 6.0) % 2 == 0
	if _age >= _lifetime:
		deactivate()
		return
	if _player == null or not is_instance_valid(_player):
		return
	var flat := Vector2(
		global_position.x - _player.global_position.x,
		global_position.z - _player.global_position.z)
	if flat.length() <= 1.8 and _age > 0.35:
		active = false
		collected.emit(self)
		deactivate()


func _rebuild_visual(item: Dictionary) -> void:
	for child in _visual.get_children():
		child.queue_free()
	var color: Color = item.get("color", Color.WHITE)
	var rarity := str(item.get("rarity", "comum"))
	# Forma por raridade (nunca só cor): comum esfera, incomum prisma,
	# raro caixa girada maior.
	var inst := MeshInstance3D.new()
	inst.mesh = _shared_mesh(rarity)
	inst.material_override = _shared_material(color)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if rarity == "raro":
		inst.rotation = Vector3(0.6, 0.6, 0.0)
		inst.scale = Vector3.ONE * 1.25
	_visual.add_child(inst)
	var ring := MeshInstance3D.new()
	ring.mesh = _shared_mesh("ring")
	ring.material_override = _shared_material(Color(color.r, color.g, color.b, 0.75))
	ring.position.y = -0.72
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(ring)
	_icon_label.text = str(item.get("icon", "◆"))
	_icon_label.modulate = color
	# Nome PT-fonte: Localization traduz via SOURCE_EN (nomes no catálogo).
	_name_label.text = str(item.get("name_pt", item_id))
	_name_label.modulate = Color.WHITE


static func _shared_mesh(key: String) -> Mesh:
	if _shared_meshes.has(key):
		return _shared_meshes[key]
	var mesh: Mesh
	match key:
		"incomum":
			var p := PrismMesh.new()
			p.size = Vector3(0.80, 0.80, 0.40)
			mesh = p
		"raro":
			var b := BoxMesh.new()
			b.size = Vector3(0.72, 0.72, 0.72)
			mesh = b
		"ring":
			var t := TorusMesh.new()
			t.inner_radius = 0.70
			t.outer_radius = 0.88
			t.rings = 28
			t.ring_segments = 6
			mesh = t
		_:
			var s := SphereMesh.new()
			s.radius = 0.44
			s.height = 0.88
			s.radial_segments = 14
			s.rings = 7
			mesh = s
	_shared_meshes[key] = mesh
	return mesh


static func _shared_material(color: Color) -> Material:
	var key := color.to_html()
	if _shared_materials.has(key):
		return _shared_materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.30)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.05
	mat.roughness = 0.25
	if color.a < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_materials[key] = mat
	return mat
