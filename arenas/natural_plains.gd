extends Node3D

const TERRAIN_SIZE := 160.0
const TERRAIN_HALF := 80.0
const GRID_RES := 80

@onready var prompt_label: Label = $HUD/PromptLabel

var _height_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _grass_density_noise: FastNoiseLite
var _rock_spots: Array[Vector3] = [] # x, z, radius
var _near_return_portal: bool = false


func _ready() -> void:
	_init_noise()
	_build_terrain()
	_build_rocks()
	_build_natural_grass()
	_build_return_portal()
	prompt_label.visible = false

	var player := $Player as CharacterBody3D
	player.global_position = Vector3(0.0, _sample_height(0.0, 6.0) + 0.2, 6.0)


func _unhandled_input(event: InputEvent) -> void:
	if _near_return_portal and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		get_tree().change_scene_to_file("res://arenas/debug_hub.tscn")


func _init_noise() -> void:
	_height_noise = FastNoiseLite.new()
	_height_noise.seed = 441122
	_height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_height_noise.frequency = 0.016
	_height_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_height_noise.fractal_octaves = 4

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = 773311
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail_noise.frequency = 0.055

	_grass_density_noise = FastNoiseLite.new()
	_grass_density_noise.seed = 994422
	_grass_density_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_grass_density_noise.frequency = 0.036
	_grass_density_noise.fractal_octaves = 3


func _sample_height(x: float, z: float) -> float:
	var base := _height_noise.get_noise_2d(x, z) * 9.5
	var bump := _detail_noise.get_noise_2d(x, z) * 1.4
	var dist := Vector2(x, z).length()
	var spawn_flat := _smoothstep(10.0, 28.0, dist)
	var edge_rise := _smoothstep(58.0, 79.0, maxf(absf(x), absf(z))) * 7.5
	return (base + bump) * spawn_flat + edge_rise


func _sample_slope_y(x: float, z: float) -> float:
	var e := 0.8
	var h_l := _sample_height(x - e, z)
	var h_r := _sample_height(x + e, z)
	var h_d := _sample_height(x, z - e)
	var h_u := _sample_height(x, z + e)
	var normal := Vector3(h_l - h_r, 2.0 * e, h_d - h_u).normalized()
	return normal.y


func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := TERRAIN_SIZE / float(GRID_RES)
	var verts: Array[Vector3] = []
	verts.resize((GRID_RES + 1) * (GRID_RES + 1))

	for gz in range(GRID_RES + 1):
		var wz := -TERRAIN_HALF + gz * step
		for gx in range(GRID_RES + 1):
			var wx := -TERRAIN_HALF + gx * step
			verts[gz * (GRID_RES + 1) + gx] = Vector3(wx, _sample_height(wx, wz), wz)

	for gz in range(GRID_RES):
		for gx in range(GRID_RES):
			var i0 := gz * (GRID_RES + 1) + gx
			var i1 := i0 + 1
			var i2 := i0 + (GRID_RES + 1)
			var i3 := i2 + 1
			_add_tri(st, verts[i0], verts[i1], verts[i3])
			_add_tri(st, verts[i0], verts[i3], verts[i2])

	st.generate_normals()
	var mesh := st.commit()

	var terrain_body := StaticBody3D.new()
	terrain_body.name = "Terrain"
	add_child(terrain_body)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = mesh
	var terrain_shader := load("res://arenas/shaders/natural_terrain.gdshader") as Shader
	if terrain_shader != null:
		var mat := ShaderMaterial.new()
		mat.shader = terrain_shader
		mesh_inst.material_override = mat
	terrain_body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	col.shape = mesh.create_trimesh_shape()
	terrain_body.add_child(col)


func _build_rocks() -> void:
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.36, 0.38, 0.42)
	rock_mat.roughness = 0.85

	var container := Node3D.new()
	container.name = "Rocks"
	add_child(container)

	var rng := RandomNumberGenerator.new()
	rng.seed = 556677

	for i in range(42):
		var rx := rng.randf_range(-68.0, 68.0)
		var rz := rng.randf_range(-68.0, 68.0)
		if Vector2(rx, rz).length() < 12.0:
			continue
		var ry := _sample_height(rx, rz)
		var radius := rng.randf_range(0.9, 3.2)

		var rock := StaticBody3D.new()
		rock.name = "Rock_%02d" % i
		rock.position = Vector3(rx, ry + radius * 0.28, rz)
		rock.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(0.0, TAU), rng.randf_range(-0.3, 0.3))
		var rock_scale := Vector3(rng.randf_range(0.85, 1.45), rng.randf_range(0.55, 1.05), rng.randf_range(0.85, 1.45))
		container.add_child(rock)

		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 1.75
		sphere.radial_segments = 7
		sphere.rings = 4
		mi.mesh = sphere
		mi.scale = rock_scale
		mi.material_override = rock_mat
		rock.add_child(mi)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(radius * 1.55 * rock_scale.x, radius * 1.35 * rock_scale.y, radius * 1.55 * rock_scale.z)
		col.shape = shape
		rock.add_child(col)

		_rock_spots.append(Vector3(rx, rz, radius * 1.35))


func _build_natural_grass() -> void:
	var grass_shader := load("res://arenas/shaders/stylized_grass.gdshader") as Shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 881199

	var buckets: Array[Array] = [[], [], [], []]
	var step := 1.45
	var limit := 70.0
	var x := -limit
	while x <= limit:
		var z := -limit
		while z <= limit:
			var px := clampf(x + rng.randf_range(-0.65, 0.65), -limit, limit)
			var pz := clampf(z + rng.randf_range(-0.65, 0.65), -limit, limit)
			if not _is_on_rock(px, pz) and _sample_slope_y(px, pz) > 0.78:
				var density := clampf((_grass_density_noise.get_noise_2d(px, pz) + 1.0) * 0.5, 0.0, 1.0)
				if rng.randf() < _smoothstep(0.24, 0.62, density):
					var py := _sample_height(px, pz) - 0.04
					var v_idx := 0
					if density > 0.62:
						v_idx = 3 if rng.randf() < 0.25 else 1
					elif rng.randf() < 0.22:
						v_idx = 2
					var h_scale := rng.randf_range(0.75, 1.25) * lerpf(0.65, 1.15, density)
					var w_scale := rng.randf_range(0.82, 1.25)
					var yaw := rng.randf_range(0.0, TAU)
					var xform := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(w_scale, h_scale, w_scale)), Vector3(px, py, pz))
					var tint := Color(rng.randf_range(0.84, 1.14), rng.randf_range(0.88, 1.15), rng.randf_range(0.78, 1.06))
					buckets[v_idx].append({"xform": xform, "tint": tint})
			z += step
		x += step

	var configs := [
		{"name": "NaturalGrass_Short", "mesh": _create_grass_mesh(5, 0.55, 0.12, 0.22, false), "root": Color(0.07, 0.24, 0.13), "tip": Color(0.28, 0.72, 0.34), "wind": 0.16},
		{"name": "NaturalGrass_Tall", "mesh": _create_grass_mesh(3, 1.2, 0.09, 0.38, false), "root": Color(0.13, 0.28, 0.12), "tip": Color(0.54, 0.82, 0.32), "wind": 0.34},
		{"name": "NaturalGrass_Teal", "mesh": _create_grass_mesh(4, 0.78, 0.1, 0.28, false), "root": Color(0.06, 0.25, 0.21), "tip": Color(0.26, 0.84, 0.64), "wind": 0.22},
		{"name": "NaturalGrass_Flower", "mesh": _create_grass_mesh(3, 0.9, 0.09, 0.26, true), "root": Color(0.09, 0.26, 0.14), "tip": Color(0.35, 0.78, 0.38), "flower": Color(1.0, 0.86, 0.35), "wind": 0.24},
	]

	var container := Node3D.new()
	container.name = "NaturalGrass"
	add_child(container)

	for i in range(configs.size()):
		if buckets[i].is_empty():
			continue
		var cfg: Dictionary = configs[i]
		var mat: Material
		if grass_shader != null:
			var sm := ShaderMaterial.new()
			sm.shader = grass_shader
			sm.set_shader_parameter("root_color", cfg["root"])
			sm.set_shader_parameter("tip_color", cfg["tip"])
			sm.set_shader_parameter("wind_strength", cfg["wind"])
			if cfg.has("flower"):
				sm.set_shader_parameter("flower_color", cfg["flower"])
			mat = sm
		else:
			var fb := StandardMaterial3D.new()
			fb.albedo_color = cfg["tip"]
			fb.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat = fb

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = cfg["mesh"]
		mm.instance_count = buckets[i].size()
		for idx in range(buckets[i].size()):
			mm.set_instance_transform(idx, buckets[i][idx]["xform"])
			mm.set_instance_color(idx, buckets[i][idx]["tint"])

		var mmi := MultiMeshInstance3D.new()
		mmi.name = cfg["name"]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		container.add_child(mmi)


func _build_return_portal() -> void:
	var portal := Node3D.new()
	portal.name = "ReturnPortal"
	portal.position = Vector3(0.0, _sample_height(0.0, -8.0), -8.0)
	add_child(portal)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.78, 1.0, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.78, 1.0)
	mat.emission_energy_multiplier = 2.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	var arch := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.6
	torus.outer_radius = 2.0
	arch.mesh = torus
	arch.rotation.x = PI * 0.5
	arch.position = Vector3(0.0, 2.2, 0.0)
	arch.material_override = mat
	portal.add_child(arch)

	var lbl := Label3D.new()
	lbl.text = "VOLTAR AO HUB DE DEBUG"
	lbl.position = Vector3(0.0, 4.7, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 38
	portal.add_child(lbl)

	var area := Area3D.new()
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 2.6
	col.shape = shape
	col.position = Vector3(0.0, 1.8, 0.0)
	area.add_child(col)
	area.body_entered.connect(func(body: Node3D):
		if body.is_in_group("player"):
			_near_return_portal = true
			var im := get_node_or_null("/root/InputManager")
			prompt_label.text = "Pressione %s — Voltar ao Hub de Debug" % (
				str(im.call("prompt", "interact")) if im != null else "[E]")
			prompt_label.visible = true
	)
	area.body_exited.connect(func(body: Node3D):
		if body.is_in_group("player"):
			_near_return_portal = false
			prompt_label.visible = false
	)
	portal.add_child(area)


func _is_on_rock(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for r in _rock_spots:
		if p.distance_to(Vector2(r.x, r.y)) <= r.z:
			return true
	return false


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _create_grass_mesh(blade_count: int, height: float, base_width: float, max_lean: float, with_flowers: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_normal := Vector3(0.0, 1.0, 0.0)

	for blade_idx in range(blade_count):
		var angle := blade_idx * (TAU / float(blade_count)) * 0.5 + blade_idx * 0.35
		var rot := Basis(Vector3.UP, angle)
		var lean := max_lean * (0.7 + 0.3 * sin(blade_idx * 2.1))
		var h := height * (0.86 + 0.24 * cos(blade_idx * 1.7))
		var w0 := base_width
		var w1 := base_width * 0.68
		var w2 := base_width * 0.32

		var b0l := rot * Vector3(-w0, 0.0, 0.0)
		var b0r := rot * Vector3(w0, 0.0, 0.0)
		var b1l := rot * Vector3(-w1, h * 0.36, lean * 0.2)
		var b1r := rot * Vector3(w1, h * 0.36, lean * 0.2)
		var b2l := rot * Vector3(-w2, h * 0.72, lean * 0.58)
		var b2r := rot * Vector3(w2, h * 0.72, lean * 0.58)
		var tip := rot * Vector3(0.0, h, lean)

		_add_uv_tri(st, up_normal, b0l, b0r, b1r, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 0.36))
		_add_uv_tri(st, up_normal, b0l, b1r, b1l, Vector2(0.0, 0.0), Vector2(1.0, 0.36), Vector2(0.0, 0.36))
		_add_uv_tri(st, up_normal, b1l, b1r, b2r, Vector2(0.0, 0.36), Vector2(1.0, 0.36), Vector2(1.0, 0.72))
		_add_uv_tri(st, up_normal, b1l, b2r, b2l, Vector2(0.0, 0.36), Vector2(1.0, 0.72), Vector2(0.0, 0.72))
		_add_uv_tri(st, up_normal, b2l, b2r, tip, Vector2(0.0, 0.72), Vector2(1.0, 0.72), Vector2(0.5, 1.0))

		if with_flowers and blade_idx < 2:
			var f_size := 0.075
			var f_top := tip + Vector3(0.0, f_size, 0.0)
			var f_bot := tip - Vector3(0.0, f_size * 0.7, 0.0)
			var f_a := tip + rot * Vector3(-f_size, 0.0, 0.0)
			var f_b := tip + rot * Vector3(f_size, 0.0, 0.0)
			_add_uv_tri(st, up_normal, f_a, f_b, f_top, Vector2(2.0, 1.0), Vector2(2.0, 1.0), Vector2(2.0, 1.0))
			_add_uv_tri(st, up_normal, f_b, f_a, f_bot, Vector2(2.0, 0.95), Vector2(2.0, 0.95), Vector2(2.0, 0.95))

	return st.commit()


func _add_uv_tri(st: SurfaceTool, normal: Vector3, a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2) -> void:
	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_normal(normal)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(normal)
	st.set_uv(uvc)
	st.add_vertex(c)
