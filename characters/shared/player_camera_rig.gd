extends Node
## Rig de câmera em terceira pessoa com anti-oclusão.
##
## A distância escolhida no zoom é mantida: o SpringArm3D não colide mais com
## blocos/terreno. Em vez de puxar a câmera, corpos estáticos entre a câmera e
## a Tsuba ficam semitransparentes e restauram ao sair da linha de visão.
## Primeira pessoa fica para depois; `camera_mode` deixa o ponto de extensão
## explícito sem mudar o comportamento atual.

@export var camera_sensitivity: float = 0.003
@export var camera_min_pitch: float = -0.85
@export var camera_max_pitch: float = 0.35
@export var camera_zoom_step: float = 1.0
@export var camera_min_distance: float = 2.5
@export var camera_max_distance: float = 20.0
@export_group("Anti-occlusion")
@export var occlusion_fade_enabled: bool = true
@export_range(0.0, 0.95, 0.01) var occlusion_fade_amount: float = 0.68
@export var occlusion_fade_speed: float = 7.0
@export var camera_mode: String = "third_person" # futuro: "first_person"

@onready var player_body: CharacterBody3D = $".."
@onready var camera_pivot: Node3D = $"../CameraPivot"
@onready var camera_arm: SpringArm3D = $"../CameraPivot/SpringArm3D"
@onready var camera: Camera3D = $"../CameraPivot/SpringArm3D/Camera3D"

var _faded: Dictionary = {} # GeometryInstance3D -> transparência alvo
var _fade_materials: Dictionary = {} # GeometryInstance3D -> estado de materiais duplicados
var _occluder_bodies: Array = []


func _ready() -> void:
	# Não encurtar a câmera ao encostar em bloco/terreno.
	camera_arm.collision_mask = 0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	_restore_all_occluders()


func get_yaw() -> float:
	return camera_pivot.rotation.y


func apply_mouse_motion(relative: Vector2) -> void:
	# Sensibilidade/inversão persistentes (item 11) multiplicam a base da cena.
	var sensitivity := camera_sensitivity
	var invert_y := false
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null:
		sensitivity *= float(settings.call("get_float", "mouse_sensitivity"))
		invert_y = bool(settings.call("get_bool", "invert_y"))
	camera_pivot.rotation.y -= relative.x * sensitivity
	var pitch_delta := relative.y * sensitivity * (1.0 if invert_y else -1.0)
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x + pitch_delta,
		camera_min_pitch,
		camera_max_pitch
	)


func zoom_in() -> void:
	camera_arm.spring_length = maxf(camera_min_distance, camera_arm.spring_length - camera_zoom_step)


func zoom_out() -> void:
	camera_arm.spring_length = minf(camera_max_distance, camera_arm.spring_length + camera_zoom_step)


func toggle_mouse_capture() -> void:
	Input.mouse_mode = (
		Input.MOUSE_MODE_VISIBLE
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		else Input.MOUSE_MODE_CAPTURED
	)


func get_occluder_bodies() -> Array:
	return _occluder_bodies.duplicate()


func get_faded_instances() -> Array:
	return _faded.keys()


func _process(delta: float) -> void:
	_process_gamepad_camera(delta)


## Analógico direito gira a câmera com deadzone/curva/sensibilidade das
## configurações (item 14). Menus abertos bloqueiam (navegação na UI).
func _process_gamepad_camera(delta: float) -> void:
	var input_manager := get_node_or_null("/root/InputManager")
	if input_manager != null and not bool(input_manager.call("gameplay_input_allowed")):
		return
	var settings := get_node_or_null("/root/GameSettings")
	var deadzone := float(settings.call("get_float", "gamepad_deadzone")) if settings != null else 0.18
	var look := Vector2(
		Input.get_axis("camera_left", "camera_right"),
		Input.get_axis("camera_up", "camera_down")
	)
	if look.length() <= deadzone:
		return
	# Reescala pós-deadzone e aplica curva para mira fina perto do centro.
	var magnitude := clampf((look.length() - deadzone) / maxf(0.01, 1.0 - deadzone), 0.0, 1.0)
	var curve := float(settings.call("get_float", "gamepad_curve")) if settings != null else 1.6
	var shaped := look.normalized() * pow(magnitude, curve)
	var sensitivity := 2.6 * (float(settings.call("get_float", "gamepad_sensitivity")) if settings != null else 1.0)
	var invert_y := bool(settings.call("get_bool", "gamepad_invert_y")) if settings != null else false
	camera_pivot.rotation.y -= shaped.x * sensitivity * delta
	var pitch_delta := -shaped.y * sensitivity * delta * (-1.0 if invert_y else 1.0)
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x + pitch_delta,
		camera_min_pitch,
		camera_max_pitch
	)


func _physics_process(delta: float) -> void:
	if occlusion_fade_enabled and camera_mode == "third_person":
		_update_occluders()
	else:
		_occluder_bodies.clear()
	_update_fade(delta)


func _update_occluders() -> void:
	var desired: Dictionary = {}
	_occluder_bodies.clear()
	if player_body == null or camera == null or not is_inside_tree():
		_set_fade_targets(desired)
		return
	var space := player_body.get_world_3d().direct_space_state
	var from := camera.global_position
	var to := player_body.global_position + Vector3.UP * 1.35
	var exclude: Array[RID] = [player_body.get_rid()]
	# Vários raios levemente deslocados pegam blocos largos e o terreno quando
	# só a borda está entre câmera e jogador, sem desvanecer a cena inteira.
	var side := camera.global_transform.basis.x.normalized()
	var up := camera.global_transform.basis.y.normalized()
	for offset in [Vector3.ZERO, side * 0.55, -side * 0.55, up * 0.45, -up * 0.45]:
		var ray_exclude := exclude.duplicate()
		for attempt in range(6):
			var query := PhysicsRayQueryParameters3D.create(from + offset, to + offset * 0.25)
			query.exclude = ray_exclude
			query.collide_with_areas = false
			query.collide_with_bodies = true
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			var collider := hit.get("collider") as Node
			var rid := hit.get("rid") as RID
			if rid.is_valid():
				ray_exclude.append(rid)
			if collider != null and _is_fadeable_body(collider):
				if not _occluder_bodies.has(collider):
					_occluder_bodies.append(collider)
				for inst in _geometry_instances_of(collider):
					desired[inst] = occlusion_fade_amount
	# Se a câmera estiver dentro/atrás de um bloco grande, o raio pode nascer
	# dentro da forma; uma esfera ao redor da câmera cobre esse caso.
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = sphere
	shape_query.transform = Transform3D(Basis.IDENTITY, from)
	shape_query.exclude = exclude
	shape_query.collide_with_areas = false
	shape_query.collide_with_bodies = true
	for hit in space.intersect_shape(shape_query, 12):
		var collider := hit.get("collider") as Node
		if collider != null and _is_fadeable_body(collider):
			if not _occluder_bodies.has(collider):
				_occluder_bodies.append(collider)
			for inst in _geometry_instances_of(collider):
				desired[inst] = occlusion_fade_amount
	_set_fade_targets(desired)


func _is_fadeable_body(node: Node) -> bool:
	if not (node is StaticBody3D):
		return false
	var current: Node = node
	while current != null:
		if current == player_body or current.is_in_group("player") or current.is_in_group("boss") or current.is_in_group("boss_hurtbox") or current.is_in_group("boss_projectile"):
			return false
		current = current.get_parent()
	return true


func _geometry_instances_of(node: Node) -> Array:
	var result: Array = []
	if node is GeometryInstance3D:
		result.append(node)
	for child in node.get_children():
		# Não atravessar para outro corpo físico aninhado; ele será detectado
		# pelo próprio raycast se também estiver ocluindo.
		if child is CollisionObject3D:
			continue
		result.append_array(_geometry_instances_of(child))
	return result


func _set_fade_targets(desired: Dictionary) -> void:
	for inst in _faded.keys():
		if not desired.has(inst):
			_faded[inst] = 0.0
	for inst in desired.keys():
		_faded[inst] = desired[inst]


func _update_fade(delta: float) -> void:
	for inst in _faded.keys():
		if inst == null or not is_instance_valid(inst):
			_faded.erase(inst)
			_fade_materials.erase(inst)
			continue
		var target := float(_faded[inst])
		var current := float(inst.get("transparency"))
		var next := move_toward(current, target, occlusion_fade_speed * delta)
		inst.set("transparency", next)
		# GeometryInstance3D.transparency sozinho não basta com material opaco:
		# duplicamos o material da instância e aplicamos alpha real, sem afetar
		# outros objetos que compartilham o material original.
		_apply_instance_alpha(inst, 1.0 - next)
		if target <= 0.001 and next <= 0.001:
			_restore_instance_material(inst)
			inst.set("transparency", 0.0)
			_faded.erase(inst)


func _apply_instance_alpha(inst: GeometryInstance3D, alpha_factor: float) -> void:
	if alpha_factor >= 0.999 and not _fade_materials.has(inst):
		return
	var state := _prepare_fade_materials(inst)
	for entry in state.get("materials", []):
		var mat: Material = entry.get("material")
		var base_alpha := float(entry.get("base_alpha", 1.0))
		if mat is BaseMaterial3D:
			var base_mat := mat as BaseMaterial3D
			base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var color := base_mat.albedo_color
			color.a = base_alpha * alpha_factor
			base_mat.albedo_color = color
		elif mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("instance_alpha", alpha_factor)


func _prepare_fade_materials(inst: GeometryInstance3D) -> Dictionary:
	if _fade_materials.has(inst):
		return _fade_materials[inst]
	var state := {
		"original_override": inst.material_override,
		"original_surfaces": [],
		"materials": [],
	}
	if inst is MeshInstance3D and (inst as MeshInstance3D).mesh != null:
		var mesh_inst := inst as MeshInstance3D
		var mesh := mesh_inst.mesh
		for surface in range(mesh.get_surface_count()):
			var original_surface := mesh_inst.get_surface_override_material(surface)
			state["original_surfaces"].append(original_surface)
			var effective: Material = inst.material_override
			if effective == null:
				effective = original_surface
			if effective == null:
				effective = mesh.surface_get_material(surface)
			var duplicated := _duplicate_fadeable_material(effective)
			mesh_inst.set_surface_override_material(surface, duplicated)
			state["materials"].append({"material": duplicated, "base_alpha": _material_base_alpha(effective)})
		inst.material_override = null
	elif inst.material_override != null:
		var duplicated := _duplicate_fadeable_material(inst.material_override)
		state["materials"].append({"material": duplicated, "base_alpha": _material_base_alpha(inst.material_override)})
		inst.material_override = duplicated
	_fade_materials[inst] = state
	return state


func _duplicate_fadeable_material(mat: Material) -> Material:
	if mat is ShaderMaterial:
		var shader_mat := mat as ShaderMaterial
		var has_alpha := false
		if shader_mat.shader != null:
			for param in shader_mat.shader.get_shader_uniform_list():
				if str(param.get("name", "")) == "instance_alpha":
					has_alpha = true
					break
		if has_alpha:
			return shader_mat.duplicate() as Material
		var fallback := StandardMaterial3D.new()
		var base_color = shader_mat.get_shader_parameter("base_color")
		fallback.albedo_color = base_color if base_color is Color else Color(0.45, 0.5, 0.58)
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		return fallback
	if mat != null:
		return mat.duplicate() as Material
	var created := StandardMaterial3D.new()
	created.albedo_color = Color(0.5, 0.55, 0.62)
	created.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return created


func _material_base_alpha(mat: Material) -> float:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).albedo_color.a
	return 1.0


func _restore_instance_material(inst: GeometryInstance3D) -> void:
	if not _fade_materials.has(inst):
		return
	var state: Dictionary = _fade_materials[inst]
	if inst is MeshInstance3D and (inst as MeshInstance3D).mesh != null:
		var mesh_inst := inst as MeshInstance3D
		var originals: Array = state.get("original_surfaces", [])
		for surface in range(mini(originals.size(), mesh_inst.mesh.get_surface_count())):
			mesh_inst.set_surface_override_material(surface, originals[surface])
	inst.material_override = state.get("original_override")
	_fade_materials.erase(inst)


func _restore_all_occluders() -> void:
	for inst in _faded.keys():
		if inst != null and is_instance_valid(inst):
			_restore_instance_material(inst)
			inst.set("transparency", 0.0)
	_faded.clear()
	_fade_materials.clear()
	_occluder_bodies.clear()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_mouse_motion(event.relative)
	elif event.is_action_pressed("zoom_in"):
		zoom_in()
	elif event.is_action_pressed("zoom_out"):
		zoom_out()
	# Esc abre a pausa (PolishOverlay), que libera/recaptura o mouse;
	# toggle_mouse_capture() continua disponível para debug.
