extends Node3D
class_name SlimeTelegraph
## Telegraphs planos do Rei Geleia: círculo de pouso, anel de onda e sombra.
##
## Fica em top_level para não herdar o movimento/escala do boss. O controlador
## posiciona cada forma em coordenadas globais da arena.

var _circle: MeshInstance3D
var _circle_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _shadow: MeshInstance3D
var _shadow_mat: StandardMaterial3D
var _time: float = 0.0


func _ready() -> void:
	top_level = true
	_circle_mat = _make_mat(Color(1.0, 0.45, 0.25, 0.44))
	_ring_mat = _make_mat(Color(1.0, 0.72, 0.30, 0.90))
	_shadow_mat = _make_mat(Color(0.02, 0.08, 0.04, 0.42))

	_circle = _make_disc(_circle_mat, 0.065)
	_ring = MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.92
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 48
	ring_mesh.ring_segments = 6
	_ring.mesh = ring_mesh
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_shadow = _make_disc(_shadow_mat, 0.055)
	_circle.name = "TelegraphCircle"
	_ring.name = "TelegraphRing"
	_shadow.name = "ShadowDisc"
	hide_all()


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.80 + 0.20 * sin(_time * 10.0)
	_circle_mat.albedo_color.a = 0.44 * pulse
	_ring_mat.albedo_color.a = 0.90 * pulse


func show_landing(center: Vector3, radius: float, color: Color) -> void:
	_circle.visible = true
	_circle.global_position = Vector3(center.x, 0.07, center.z)
	_circle.scale = Vector3(radius, 1.0, radius)
	_ring.visible = true
	_ring.global_position = Vector3(center.x, 0.09, center.z)
	_ring.scale = Vector3(radius, 1.0, radius)
	_set_color(_circle_mat, color, 0.44)
	_set_color(_ring_mat, color.lightened(0.25), 0.90)


func show_wave(center: Vector3, radius: float, color: Color) -> void:
	_circle.visible = false
	_ring.visible = true
	_ring.global_position = Vector3(center.x, 0.10, center.z)
	_ring.scale = Vector3(maxf(0.1, radius), 1.0, maxf(0.1, radius))
	_set_color(_ring_mat, color, 0.92)


func show_shadow(center: Vector3, radius: float) -> void:
	_shadow.visible = true
	_shadow.global_position = Vector3(center.x, 0.055, center.z)
	_shadow.scale = Vector3(radius, 1.0, radius)


func hide_landing() -> void:
	_circle.visible = false
	_ring.visible = false


func hide_all() -> void:
	hide_landing()
	if _shadow != null:
		_shadow.visible = false


func _make_disc(mat: Material, y: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = 0.045
	mesh.radial_segments = 44
	inst.mesh = mesh
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.position.y = y
	add_child(inst)
	return inst


func _set_color(mat: StandardMaterial3D, color: Color, alpha: float) -> void:
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission = color


func _make_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 1.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
