extends Node3D
class_name VesperTelegraph
## Telegraphs da Vesper: fios, linhas perigosas, anéis quebrados, círculos
## seguros do eclipse e sombra do boss.
##
## Pool fixo de cilindros/discos em top_level; o controlador envia segmentos
## em coordenadas globais a cada frame conforme o padrão ativo.

const MAX_LINES := 96
const MAX_DISCS := 16

var _lines: Array[MeshInstance3D] = []
var _discs: Array[MeshInstance3D] = []
var _mats: Dictionary = {}
var _time: float = 0.0


func _ready() -> void:
	top_level = true
	_mats["thread"] = _make_mat(Color(1.0, 0.72, 0.30, 0.34), 1.15)
	_mats["thread_broken"] = _make_mat(Color(0.62, 0.48, 0.95, 0.18), 0.7)
	_mats["warning"] = _make_mat(Color(1.0, 0.55, 0.18, 0.66), 1.6)
	_mats["danger"] = _make_mat(Color(1.0, 0.16, 0.42, 0.88), 2.4)
	_mats["safe"] = _make_mat(Color(0.38, 1.0, 0.62, 0.42), 1.35)
	_mats["safe_ring"] = _make_mat(Color(0.55, 1.0, 0.68, 0.92), 2.0)
	_mats["shadow"] = _make_mat(Color(0.03, 0.015, 0.07, 0.46), 0.25)
	_mats["eclipse"] = _make_mat(Color(0.62, 0.28, 1.0, 0.24), 1.7)
	for i in range(MAX_LINES):
		var line := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 1.0
		mesh.radial_segments = 7
		line.mesh = mesh
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.visible = false
		add_child(line)
		_lines.append(line)
	for i in range(MAX_DISCS):
		var disc := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 1.0
		mesh.bottom_radius = 1.0
		mesh.height = 0.055
		mesh.radial_segments = 44
		disc.mesh = mesh
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.visible = false
		add_child(disc)
		_discs.append(disc)


func _process(delta: float) -> void:
	_time += delta
	var pulse := 0.82 + 0.18 * sin(_time * 10.0)
	(_mats["warning"] as StandardMaterial3D).albedo_color.a = 0.66 * pulse
	(_mats["danger"] as StandardMaterial3D).albedo_color.a = 0.88 * pulse
	(_mats["safe"] as StandardMaterial3D).albedo_color.a = 0.42 * (0.88 + 0.12 * sin(_time * 5.0))


## specs: [{from: Vector3, to: Vector3, radius: float, kind: String}]
func show_lines(specs: Array) -> void:
	for i in range(_lines.size()):
		var line := _lines[i]
		if i >= specs.size():
			line.visible = false
			continue
		var spec: Dictionary = specs[i]
		var from_pos: Vector3 = spec.get("from", Vector3.ZERO)
		var to_pos: Vector3 = spec.get("to", Vector3.ZERO)
		var length := from_pos.distance_to(to_pos)
		if length < 0.01:
			line.visible = false
			continue
		var radius := float(spec.get("radius", 0.08))
		var kind := str(spec.get("kind", "thread"))
		line.visible = true
		line.name = "SafeTelegraphLine" if kind.begins_with("safe") else ("DangerTelegraphLine" if kind in ["danger", "warning"] else "ThreadLine")
		line.material_override = _mats.get(kind, _mats["thread"])
		line.global_position = (from_pos + to_pos) * 0.5
		line.scale = Vector3(radius, length, radius)
		var direction := (to_pos - from_pos).normalized()
		if absf(direction.dot(Vector3.UP)) > 0.98:
			line.global_rotation = Vector3.ZERO
		else:
			line.global_transform.basis = Basis.looking_at(direction, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
			line.scale = Vector3(radius, length, radius)


## specs: [{center: Vector3, radius: float, kind: String}]
func show_discs(specs: Array) -> void:
	for i in range(_discs.size()):
		var disc := _discs[i]
		if i >= specs.size():
			disc.visible = false
			continue
		var spec: Dictionary = specs[i]
		var center: Vector3 = spec.get("center", Vector3.ZERO)
		var radius := float(spec.get("radius", 1.0))
		var kind := str(spec.get("kind", "warning"))
		disc.visible = true
		disc.name = "SafeTelegraphDisc" if kind.begins_with("safe") else ("DangerTelegraphDisc" if kind in ["danger", "warning", "eclipse"] else "ShadowDisc")
		disc.material_override = _mats.get(kind, _mats["warning"])
		disc.global_position = Vector3(center.x, center.y, center.z)
		disc.global_rotation = Vector3.ZERO
		disc.scale = Vector3(radius, 1.0, radius)


func append_broken_ring(specs: Array, center: Vector3, radius: float, gap_angle: float, gap_width: float, kind: String, line_radius: float = 0.16) -> void:
	var segments := 36
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var mid := (a0 + a1) * 0.5
		if absf(angle_difference(mid, gap_angle)) < gap_width * 0.5:
			continue
		specs.append({
			"from": center + Vector3(sin(a0), 0.0, cos(a0)) * radius,
			"to": center + Vector3(sin(a1), 0.0, cos(a1)) * radius,
			"radius": line_radius,
			"kind": kind,
		})


func append_ring(specs: Array, center: Vector3, radius: float, kind: String, line_radius: float = 0.12) -> void:
	append_broken_ring(specs, center, radius, 0.0, 0.0, kind, line_radius)


func hide_all() -> void:
	show_lines([])
	show_discs([])


func _make_mat(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
