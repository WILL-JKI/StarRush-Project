extends Node
## Rig de câmera terceira/primeira pessoa (etapa 21).
##
## Terceira pessoa continua o padrão e mantém o anti-oclusão: a distância do
## zoom não é encurtada por blocos/terreno; oclusores estáticos ficam
## semitransparentes. Primeira pessoa é opcional (V/Share, remapeável ou
## preferência nas configurações), com transição suave, corpo em "só sombra",
## viewmodel procedural da arma/personagem, FOV e head bob configuráveis.

signal camera_mode_changed(mode: String)

const MODE_THIRD_PERSON := "third_person"
const MODE_FIRST_PERSON := "first_person"
const CharacterVariantVisualScript := preload("res://characters/shared/character_variant_visual.gd")
const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")

@export var camera_sensitivity: float = 0.003
@export var camera_min_pitch: float = -0.85
@export var camera_max_pitch: float = 0.35
@export var camera_zoom_step: float = 1.0
@export var camera_min_distance: float = 2.5
@export var camera_max_distance: float = 20.0
@export_group("First person")
@export var first_person_eye_height: float = 1.62
@export var first_person_min_pitch: float = -1.25
@export var first_person_max_pitch: float = 1.25
@export var camera_transition_duration: float = 0.28
@export_group("Anti-occlusion")
@export var occlusion_fade_enabled: bool = true
@export_range(0.0, 0.95, 0.01) var occlusion_fade_amount: float = 0.68
@export var occlusion_fade_speed: float = 7.0
@export var camera_mode: String = MODE_THIRD_PERSON

@onready var player_body: CharacterBody3D = $".."
@onready var camera_pivot: Node3D = $"../CameraPivot"
@onready var camera_arm: SpringArm3D = $"../CameraPivot/SpringArm3D"
@onready var camera: Camera3D = $"../CameraPivot/SpringArm3D/Camera3D"

var _faded: Dictionary = {} # GeometryInstance3D -> transparência alvo
var _fade_materials: Dictionary = {} # GeometryInstance3D -> estado de materiais duplicados
var _occluder_bodies: Array = []
var _base_pivot_height: float = 1.35
var _third_person_distance: float = 5.5
var _third_person_pitch: float = -0.28
var _first_person_pitch: float = 0.0
var _third_person_fov: float = 70.0
var _transition_t: float = 1.0
var _transition_from: Dictionary = {}
var _transition_to: Dictionary = {}
var _body_hidden: bool = false
var _viewmodel_root: Node3D
var _viewmodel_visual: Node3D
var _viewmodel_key: String = ""
var _variant_instance_id: int = 0
var _bob_phase: float = 0.0
var _applying_preference: bool = false


func _ready() -> void:
	# Não encurtar a câmera ao encostar em bloco/terreno.
	camera_arm.collision_mask = 0
	_base_pivot_height = camera_pivot.position.y
	_third_person_distance = camera_arm.spring_length
	_third_person_pitch = camera_pivot.rotation.x
	_third_person_fov = camera.fov
	_build_viewmodel_root()
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null and settings.has_signal("settings_changed"):
		settings.settings_changed.connect(_on_settings_changed)
	var preferred := MODE_THIRD_PERSON
	if settings != null:
		preferred = _sanitize_mode(str(settings.call("get_value", "camera_mode_preference")))
	set_camera_mode(preferred, true, false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _exit_tree() -> void:
	_restore_all_occluders()


func get_yaw() -> float:
	return camera_pivot.rotation.y


func is_first_person() -> bool:
	# Durante a primeira metade da transição a câmera ainda está atrás do
	# corpo; tiro/facing só viram "de primeira pessoa" quando ela chega.
	return camera_mode == MODE_FIRST_PERSON and _transition_t >= 0.5


func is_first_person_target() -> bool:
	return camera_mode == MODE_FIRST_PERSON


func camera_transition_progress() -> float:
	return _transition_t


func toggle_camera_mode() -> String:
	set_camera_mode(
		MODE_THIRD_PERSON if camera_mode == MODE_FIRST_PERSON else MODE_FIRST_PERSON
	)
	return camera_mode


func set_camera_mode(mode: String, instant: bool = false, persist: bool = true) -> void:
	var clean := _sanitize_mode(mode)
	if clean == camera_mode and _transition_t >= 1.0 and not instant:
		return
	# Guarda o pitch de cada modo: voltar para terceira pessoa não herda um
	# pitch extremo de olhar para cima/baixo da primeira pessoa.
	if camera_mode == MODE_FIRST_PERSON:
		_first_person_pitch = camera_pivot.rotation.x
	else:
		_third_person_pitch = camera_pivot.rotation.x
		if _transition_t >= 1.0:
			_third_person_distance = camera_arm.spring_length
	camera_mode = clean
	if persist:
		var settings := get_node_or_null("/root/GameSettings")
		if settings != null and str(settings.call("get_value", "camera_mode_preference")) != clean:
			_applying_preference = true
			settings.call("set_value", "camera_mode_preference", clean)
			_applying_preference = false
	if clean == MODE_FIRST_PERSON:
		_restore_all_occluders()
	_transition_from = {
		"distance": camera_arm.spring_length,
		"height": camera_pivot.position.y,
		"pitch": camera_pivot.rotation.x,
		"fov": camera.fov,
	}
	_transition_to = {
		"distance": 0.01 if clean == MODE_FIRST_PERSON else _third_person_distance,
		"height": first_person_eye_height if clean == MODE_FIRST_PERSON else _base_pivot_height,
		"pitch": _first_person_pitch if clean == MODE_FIRST_PERSON else _third_person_pitch,
		"fov": _first_person_fov() if clean == MODE_FIRST_PERSON else _third_person_fov,
	}
	_transition_t = 1.0 if instant or camera_transition_duration <= 0.0 else 0.0
	_apply_transition()
	_sync_variant_visual(true)
	camera_mode_changed.emit(camera_mode)


func _sanitize_mode(mode: String) -> String:
	return mode if mode in [MODE_THIRD_PERSON, MODE_FIRST_PERSON] else MODE_THIRD_PERSON


func _first_person_fov() -> float:
	var settings := get_node_or_null("/root/GameSettings")
	return clampf(float(settings.call("get_float", "first_person_fov")), 60.0, 100.0) \
		if settings != null else 75.0


func _on_settings_changed(key: String) -> void:
	if _applying_preference:
		return
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return
	if key == "" or key == "camera_mode_preference":
		var preferred := _sanitize_mode(str(settings.call("get_value", "camera_mode_preference")))
		if preferred != camera_mode:
			set_camera_mode(preferred, false, false)
	if key == "" or key == "first_person_fov":
		if camera_mode == MODE_FIRST_PERSON:
			_transition_to["fov"] = _first_person_fov()
			if _transition_t >= 1.0:
				camera.fov = _first_person_fov()


func _pitch_limits() -> Vector2:
	if camera_mode == MODE_FIRST_PERSON:
		return Vector2(first_person_min_pitch, first_person_max_pitch)
	return Vector2(camera_min_pitch, camera_max_pitch)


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
	var limits := _pitch_limits()
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x + pitch_delta,
		limits.x,
		limits.y
	)


func zoom_in() -> void:
	if camera_mode == MODE_FIRST_PERSON:
		_adjust_first_person_fov(-2.0)
		return
	_third_person_distance = maxf(camera_min_distance, _third_person_distance - camera_zoom_step)
	if _transition_t >= 1.0:
		camera_arm.spring_length = _third_person_distance
	else:
		_transition_to["distance"] = _third_person_distance


func zoom_out() -> void:
	if camera_mode == MODE_FIRST_PERSON:
		_adjust_first_person_fov(2.0)
		return
	_third_person_distance = minf(camera_max_distance, _third_person_distance + camera_zoom_step)
	if _transition_t >= 1.0:
		camera_arm.spring_length = _third_person_distance
	else:
		_transition_to["distance"] = _third_person_distance


func _adjust_first_person_fov(delta_fov: float) -> void:
	# Scroll/LB/RB em primeira pessoa ajusta o FOV (zoom óptico simples) e
	# persiste nas configurações; o slider em F2 mostra o mesmo valor.
	var settings := get_node_or_null("/root/GameSettings")
	var next := clampf(_first_person_fov() + delta_fov, 60.0, 100.0)
	if settings != null:
		settings.call("set_value", "first_person_fov", next)
	_transition_to["fov"] = next
	if _transition_t >= 1.0:
		camera.fov = next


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


func viewmodel_visible() -> bool:
	return _viewmodel_root != null and _viewmodel_root.visible


func body_hidden_for_first_person() -> bool:
	return _body_hidden


func _process(delta: float) -> void:
	_process_gamepad_camera(delta)
	if _transition_t < 1.0:
		_transition_t = minf(1.0, _transition_t + delta / maxf(0.01, camera_transition_duration))
		_apply_transition()
	_sync_variant_visual(false)
	_update_head_bob(delta)


func _apply_transition() -> void:
	if _transition_from.is_empty() or _transition_to.is_empty():
		return
	var t := _transition_t * _transition_t * (3.0 - 2.0 * _transition_t) # smoothstep
	camera_arm.spring_length = lerpf(
		float(_transition_from["distance"]), float(_transition_to["distance"]), t)
	camera_pivot.position.y = lerpf(
		float(_transition_from["height"]), float(_transition_to["height"]), t)
	camera_pivot.rotation.x = lerpf(
		float(_transition_from["pitch"]), float(_transition_to["pitch"]), t)
	camera.fov = lerpf(float(_transition_from["fov"]), float(_transition_to["fov"]), t)
	if camera_mode == MODE_FIRST_PERSON:
		_set_body_hidden(_transition_t >= 0.55)
		if _viewmodel_root != null:
			_viewmodel_root.visible = _transition_t >= 0.35
	else:
		_set_body_hidden(camera_arm.spring_length < 1.35 and _transition_t < 0.85)
		if _viewmodel_root != null:
			_viewmodel_root.visible = _transition_t < 0.65


func _set_body_hidden(hidden: bool) -> void:
	if _body_hidden == hidden:
		return
	_body_hidden = hidden
	var visual_root := player_body.get_node_or_null("Visual")
	if visual_root != null:
		for node in visual_root.find_children("*", "MeshInstance3D", true, false):
			var mesh_inst := node as MeshInstance3D
			if not mesh_inst.has_meta("camera_original_cast_shadow"):
				mesh_inst.set_meta("camera_original_cast_shadow", int(mesh_inst.cast_shadow))
			mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hidden \
				else int(mesh_inst.get_meta("camera_original_cast_shadow"))
	var variant := player_body.get_node_or_null("CharacterVariantVisual")
	if variant != null and variant.has_method("set_first_person_body_hidden"):
		variant.call("set_first_person_body_hidden", hidden)
	var root_label := player_body.get_node_or_null("RootLabel") as Label3D
	if root_label != null and hidden:
		root_label.visible = false


func _build_viewmodel_root() -> void:
	_viewmodel_root = Node3D.new()
	_viewmodel_root.name = "FirstPersonViewmodel"
	_viewmodel_root.position = Vector3(0.34, -0.29, -0.72)
	_viewmodel_root.rotation = Vector3(0.08, PI, -0.18) # arma aponta para +Z no mundo
	_viewmodel_root.visible = false
	camera.add_child(_viewmodel_root)


func _sync_variant_visual(force: bool) -> void:
	var variant := player_body.get_node_or_null("CharacterVariantVisual")
	var variant_id := variant.get_instance_id() if variant != null else 0
	var character_id := str(variant.get("character_id")) if variant != null else "tsuba"
	var weapon_id := str(variant.get("weapon_id")) if variant != null else "bolt"
	var key := "%s|%s" % [character_id, weapon_id]
	if variant_id != _variant_instance_id:
		_variant_instance_id = variant_id
		if variant != null and variant.has_method("set_first_person_body_hidden"):
			variant.call("set_first_person_body_hidden", _body_hidden)
	if not force and key == _viewmodel_key and _viewmodel_visual != null:
		return
	_viewmodel_key = key
	if _viewmodel_visual != null and is_instance_valid(_viewmodel_visual):
		_viewmodel_root.remove_child(_viewmodel_visual)
		_viewmodel_visual.queue_free()
	var visual = CharacterVariantVisualScript.new()
	visual.name = "ViewmodelVariant"
	_viewmodel_root.add_child(visual)
	visual.call(
		"setup_viewmodel",
		ShopCatalogScript.get_character(character_id),
		WeaponCatalogScript.get_weapon(weapon_id)
	)
	_viewmodel_visual = visual


func _update_head_bob(delta: float) -> void:
	var settings := get_node_or_null("/root/GameSettings")
	var intensity := float(settings.call("get_float", "first_person_head_bob")) \
		if settings != null else 0.35
	var horizontal_speed := Vector2(player_body.velocity.x, player_body.velocity.z).length()
	var active := is_first_person() and intensity > 0.001 and player_body.is_on_floor() \
		and horizontal_speed > 0.6
	if active:
		_bob_phase += delta * (5.2 + horizontal_speed * 0.72)
		var amplitude := 0.034 * intensity * clampf(horizontal_speed / 8.0, 0.35, 1.25)
		camera.position = Vector3(
			sin(_bob_phase * 0.5) * amplitude * 0.45,
			-absf(sin(_bob_phase)) * amplitude,
			0.0
		)
		if _viewmodel_root != null:
			_viewmodel_root.position = Vector3(
				0.34 + sin(_bob_phase * 0.5) * amplitude * 0.35,
				-0.29 + sin(_bob_phase) * amplitude * 0.55,
				-0.72
			)
	else:
		camera.position = camera.position.move_toward(Vector3.ZERO, delta * 0.35)
		if _viewmodel_root != null:
			_viewmodel_root.position = _viewmodel_root.position.move_toward(
				Vector3(0.34, -0.29, -0.72), delta * 0.8)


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
	var limits := _pitch_limits()
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x + pitch_delta,
		limits.x,
		limits.y
	)


func _physics_process(delta: float) -> void:
	if occlusion_fade_enabled and camera_mode == MODE_THIRD_PERSON:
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
		return
	var input_manager := get_node_or_null("/root/InputManager")
	if input_manager != null and not bool(input_manager.call("gameplay_input_allowed")):
		return
	if event.is_action_pressed("toggle_camera"):
		var health := player_body.get_node_or_null("Health")
		if health != null and float(health.get("current_hp")) <= 0.0:
			return
		toggle_camera_mode()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("zoom_in"):
		zoom_in()
	elif event.is_action_pressed("zoom_out"):
		zoom_out()
	# Esc abre a pausa (PolishOverlay), que libera/recaptura o mouse;
	# toggle_mouse_capture() continua disponível para debug.
