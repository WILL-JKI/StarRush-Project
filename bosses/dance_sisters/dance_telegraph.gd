extends Node3D
class_name DanceTelegraph
## Telegraphs planos e legíveis no chão para investidas e slams.

var _line: MeshInstance3D
var _line_mat: StandardMaterial3D
var _circle: MeshInstance3D
var _circle_mat: StandardMaterial3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _time: float = 0.0
var _base_alpha: float = 0.56


func _ready() -> void:
	_line_mat = _make_mat(Color(1.0, 0.35, 0.55, _base_alpha))
	_circle_mat = _make_mat(Color(1.0, 0.45, 0.35, _base_alpha * 0.82))
	_ring_mat = _make_mat(Color(1.0, 0.72, 0.35, 0.88))

	_line = MeshInstance3D.new()
	_line.name = "TelegraphLine"
	var line_mesh := BoxMesh.new()
	line_mesh.size = Vector3(1.0, 0.045, 1.0)
	_line.mesh = line_mesh
	_line.material_override = _line_mat
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)

	_circle = MeshInstance3D.new()
	_circle.name = "TelegraphCircle"
	var circle_mesh := CylinderMesh.new()
	circle_mesh.top_radius = 1.0
	circle_mesh.bottom_radius = 1.0
	circle_mesh.height = 0.045
	circle_mesh.radial_segments = 40
	_circle.mesh = circle_mesh
	_circle.material_override = _circle_mat
	_circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_circle)

	_ring = MeshInstance3D.new()
	_ring.name = "TelegraphRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.92
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 44
	ring_mesh.ring_segments = 6
	_ring.mesh = ring_mesh
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	hide_all()


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.88 + 0.12 * sin(_time * 11.0)
	_line_mat.albedo_color.a = _base_alpha * pulse
	_circle_mat.albedo_color.a = _base_alpha * 0.82 * pulse
	_ring_mat.albedo_color.a = 0.88 * pulse


func show_line(from_pos: Vector3, to_pos: Vector3, width: float, color: Color) -> void:
	hide_all()
	var flat_from := Vector3(from_pos.x, 0.07, from_pos.z)
	var flat_to := Vector3(to_pos.x, 0.07, to_pos.z)
	var delta_pos := flat_to - flat_from
	var length := maxf(0.1, delta_pos.length())
	_line.visible = true
	_line.global_position = (flat_from + flat_to) * 0.5
	_line.rotation = Vector3(0.0, atan2(delta_pos.x, delta_pos.z), 0.0)
	_line.scale = Vector3(width, 1.0, length)
	_set_color(_line_mat, color, _base_alpha)


func show_circle(center: Vector3, radius: float, color: Color) -> void:
	hide_all()
	var flat_center := Vector3(center.x, 0.07, center.z)
	_circle.visible = true
	_circle.global_position = flat_center
	_circle.scale = Vector3(radius, 1.0, radius)
	_ring.visible = true
	_ring.global_position = flat_center + Vector3.UP * 0.015
	_ring.scale = Vector3(radius, 1.0, radius)
	_set_color(_circle_mat, color, _base_alpha * 0.82)
	_set_color(_ring_mat, color.lightened(0.25), 0.88)


func show_ring(center: Vector3, radius: float, color: Color) -> void:
	hide_all()
	_ring.visible = true
	_ring.global_position = Vector3(center.x, 0.09, center.z)
	_ring.scale = Vector3(radius, 1.0, radius)
	_set_color(_ring_mat, color, 0.88)


func hide_all() -> void:
	if _line != null:
		_line.visible = false
	if _circle != null:
		_circle.visible = false
	if _ring != null:
		_ring.visible = false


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
	mat.emission_energy_multiplier = 1.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	return mat
