extends Node3D
## Marcador amigo de previsão de pouso: anel + cruz + ponto, sem colisão.
## Processa sempre só para sumir sob pausa/menus; a posição é calculada pelo
## controlador do jogador na física normal.

var _materials: Array[StandardMaterial3D] = []
var _pulse_time: float = 0.0


func _ready() -> void:
	name = "LandingPreviewMarker"
	top_level = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_meshes()


func _process(delta: float) -> void:
	if get_tree().paused:
		visible = false
		return
	if not visible:
		return
	_pulse_time += delta
	var pulse := 1.0 + sin(_pulse_time * 7.0) * 0.045
	scale = Vector3.ONE * pulse


func show_at(world_position: Vector3, surface_normal: Vector3, high_contrast: bool) -> void:
	var normal := surface_normal.normalized() if surface_normal.length_squared() > 0.01 else Vector3.UP
	global_position = world_position + normal * 0.045
	var x_axis := Vector3.RIGHT.cross(normal)
	if x_axis.length_squared() < 0.01:
		x_axis = Vector3.FORWARD.cross(normal)
	x_axis = x_axis.normalized()
	var z_axis := x_axis.cross(normal).normalized()
	global_transform.basis = Basis(x_axis, normal, z_axis)
	var color := Color(0.55, 1.0, 1.0, 0.98) if high_contrast else Color(0.35, 0.92, 1.0, 0.92)
	for material in _materials:
		material.albedo_color = color
		material.emission = color
	visible = true


func hide_marker() -> void:
	visible = false


func _build_meshes() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.35, 0.92, 1.0, 0.92)
	material.emission_enabled = true
	material.emission = Color(0.35, 0.92, 1.0)
	material.emission_energy_multiplier = 2.4
	material.no_depth_test = false
	_materials.append(material)

	var ring := MeshInstance3D.new()
	ring.name = "LandingPreviewRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.44
	torus.outer_radius = 0.62
	torus.rings = 40
	torus.ring_segments = 8
	ring.mesh = torus
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	for spec in [
		{"name": "LandingPreviewCrossX", "size": Vector3(0.98, 0.06, 0.22)},
		{"name": "LandingPreviewCrossZ", "size": Vector3(0.22, 0.06, 0.98)},
	]:
		var bar := MeshInstance3D.new()
		bar.name = str(spec["name"])
		var box := BoxMesh.new()
		box.size = spec["size"]
		bar.mesh = box
		bar.material_override = material
		bar.position.y = 0.012
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bar)

	var dot := MeshInstance3D.new()
	dot.name = "LandingPreviewDot"
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	sphere.radial_segments = 16
	sphere.rings = 8
	dot.mesh = sphere
	dot.material_override = material
	dot.position.y = 0.035
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dot)
