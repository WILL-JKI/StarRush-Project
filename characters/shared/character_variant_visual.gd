extends Node3D
class_name CharacterVariantVisual

## Variante visual procedural dos personagens + arma inicial (item 17).
##
## Tsuba/Yuna/Bram ainda compartilham o modelo rigado, então a identidade
## vem de silhueta adicional legível à distância: crista/ombros/escudo,
## cores próprias e arma flutuante com forma distinta por estilo. Sem
## colisão e sem sombra; acessórios ganham o mesmo outline stencil do
## modelo base (item 18) para a silhueta não sumir no meio da horda.

var character_id: String = "tsuba"
var weapon_id: String = "bolt"
var is_viewmodel: bool = false
var _first_person_body_hidden: bool = false

var _weapon_root: Node3D
var _float_parts: Array[Node3D] = []
var _base_positions: Dictionary = {}
var _time: float = 0.0
var _outline_color := Color(0.45, 0.95, 1.0)


static func attach_to(player: Node, character: Dictionary, weapon: Dictionary) -> CharacterVariantVisual:
	var old := player.get_node_or_null("CharacterVariantVisual")
	if old != null:
		old.queue_free()
		player.remove_child(old)
	var visual := CharacterVariantVisual.new()
	visual.name = "CharacterVariantVisual"
	player.add_child(visual)
	visual.setup(character, weapon)
	return visual


## Viewmodel de primeira pessoa (etapa 21): só a arma procedural e um
## amuleto com a cor do personagem, para a identidade continuar legível sem
## o corpo bloquear a mira. A geometria aponta para +Z; o CameraRig gira o
## conjunto para a frente da câmera (-Z).
func setup_viewmodel(character: Dictionary, weapon: Dictionary) -> void:
	is_viewmodel = true
	scale = Vector3.ONE * 0.22
	_outline_color = character.get("outline_color", Color(0.45, 0.95, 1.0))
	character_id = str(character.get("id", "tsuba"))
	weapon_id = str(weapon.get("id", "bolt"))
	for child in get_children():
		child.queue_free()
		remove_child(child)
	_float_parts.clear()
	_base_positions.clear()
	var accent: Color = character.get("accessory_color", Color(0.45, 0.95, 1.0))
	_weapon_root = Node3D.new()
	_weapon_root.name = "ViewmodelWeapon"
	_weapon_root.position = Vector3.ZERO
	add_child(_weapon_root)
	_build_weapon(weapon)
	# Amuleto pequeno ao lado da arma: cor/silhueta do personagem no canto
	# da tela, sem virar uma segunda arma nem cobrir o crosshair.
	var charm := _add_prism(
		"ViewmodelCharacterCharm", Vector3(-0.52, -0.28, -0.12),
		Vector3(0.16, 0.34, 0.16), accent, Vector3(0.0, 0.0, 0.35), _weapon_root
	)
	# Perto da câmera, a emissão do mundo estoura para branco; o viewmodel
	# usa metade da energia para manter cor/forma legíveis.
	for node in find_children("*", "MeshInstance3D", true, false):
		var material := (node as MeshInstance3D).material_override as StandardMaterial3D
		if material != null:
			material.emission_energy_multiplier = 0.55
	_register_float(charm, 0.035, 2.4, 1.2)
	_register_float(_weapon_root, 0.025, 1.9)


## Em primeira pessoa o corpo/acessórios viram "só sombra": somem da câmera
## sem apagar a sombra no chão. A arma flutuante do mundo some porque o
## viewmodel assume esse papel. Restaurar devolve o cast_shadow original.
func set_first_person_body_hidden(hidden: bool) -> void:
	if is_viewmodel:
		return
	_first_person_body_hidden = hidden
	if _weapon_root != null and is_instance_valid(_weapon_root):
		_weapon_root.visible = not hidden
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		if _weapon_root != null and _weapon_root.is_ancestor_of(mesh_inst):
			continue
		if not mesh_inst.has_meta("camera_original_cast_shadow"):
			mesh_inst.set_meta("camera_original_cast_shadow", int(mesh_inst.cast_shadow))
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if hidden \
			else int(mesh_inst.get_meta("camera_original_cast_shadow"))


func first_person_body_hidden() -> bool:
	return _first_person_body_hidden


func setup(character: Dictionary, weapon: Dictionary) -> void:
	is_viewmodel = false
	# O rig da Tsuba tem ~0,98m de altura; as peças são desenhadas em
	# escala 1,8m e reduzidas aqui para abraçar o modelo sem engolir.
	scale = Vector3.ONE * 0.56
	_outline_color = character.get("outline_color", Color(0.45, 0.95, 1.0))
	character_id = str(character.get("id", "tsuba"))
	weapon_id = str(weapon.get("id", "bolt"))
	for child in get_children():
		child.queue_free()
		remove_child(child)
	_float_parts.clear()
	_base_positions.clear()
	var accent: Color = character.get("accessory_color", Color(0.45, 0.95, 1.0))
	var dark := accent.darkened(0.55)
	match character_id:
		"yuna":
			_build_yuna(accent, dark)
		"bram":
			_build_bram(accent, dark)
		_:
			_build_tsuba(accent, dark)
	_weapon_root = Node3D.new()
	_weapon_root.name = "FloatingWeapon"
	_weapon_root.position = Vector3(0.78, 1.48, 0.18)
	add_child(_weapon_root)
	_build_weapon(weapon)
	_register_float(_weapon_root, 0.10, 1.7)
	if _first_person_body_hidden:
		set_first_person_body_hidden(true)


func _process(delta: float) -> void:
	_time += delta
	for part in _float_parts:
		if not is_instance_valid(part):
			continue
		var data: Dictionary = _base_positions.get(part.get_instance_id(), {})
		var base: Vector3 = data.get("position", part.position)
		var amplitude := float(data.get("amplitude", 0.06))
		var speed := float(data.get("speed", 2.0))
		part.position = base + Vector3.UP * sin(_time * speed + float(data.get("phase", 0.0))) * amplitude
		part.rotation.y += delta * float(data.get("spin", 0.0))


func _build_tsuba(accent: Color, dark: Color) -> void:
	# Crista de exploradora + ombros leves + cachecol: silhueta equilibrada.
	_add_box("TsubaCrest", Vector3(0.0, 2.08, -0.05), Vector3(0.16, 0.42, 0.52), accent, Vector3(-0.28, 0.0, 0.0))
	_add_box("TsubaCrestTip", Vector3(0.0, 2.28, -0.22), Vector3(0.10, 0.28, 0.28), Color(0.75, 1.0, 0.88), Vector3(-0.55, 0.0, 0.0))
	_add_box("TsubaShoulderL", Vector3(-0.48, 1.62, 0.0), Vector3(0.34, 0.18, 0.42), dark, Vector3(0.0, 0.0, 0.22))
	_add_box("TsubaShoulderR", Vector3(0.48, 1.62, 0.0), Vector3(0.34, 0.18, 0.42), dark, Vector3(0.0, 0.0, -0.22))
	var scarf := _add_torus("TsubaScarf", Vector3(0.0, 1.78, 0.0), 0.30, 0.42, accent)
	scarf.rotation.x = PI * 0.5
	_add_box("TsubaScarfTail", Vector3(-0.28, 1.42, -0.28), Vector3(0.18, 0.62, 0.08), accent, Vector3(0.22, 0.0, 0.18))
	var shard := _add_prism("TsubaShard", Vector3(-0.72, 2.02, -0.10), Vector3(0.24, 0.58, 0.24), accent)
	_register_float(shard, 0.08, 2.2, 1.4)


func _build_yuna(accent: Color, dark: Color) -> void:
	# Twin shards + asas inclinadas + halo: leitura de velocidade/cometa.
	var halo := _add_torus("YunaHalo", Vector3(0.0, 2.22, 0.0), 0.34, 0.43, accent)
	halo.rotation.x = PI * 0.42
	_register_float(halo, 0.05, 2.6, 0.8)
	for side in [-1.0, 1.0]:
		var wing := _add_prism(
			"YunaWing%s" % ("L" if side < 0.0 else "R"),
			Vector3(0.58 * side, 1.72, -0.30),
			Vector3(0.72, 0.16, 0.30),
			accent,
			Vector3(0.0, -0.35 * side, 0.55 * side)
		)
		wing.scale.x = 1.25
		var shard := _add_prism(
			"YunaShard%s" % ("L" if side < 0.0 else "R"),
			Vector3(0.72 * side, 2.08, -0.08),
			Vector3(0.22, 0.72, 0.22),
			Color(1.0, 0.72, 0.95),
			Vector3(0.0, 0.0, -0.38 * side)
		)
		_register_float(shard, 0.11, 3.1, 2.0 * side)
		_add_box(
			"YunaRibbon%s" % ("L" if side < 0.0 else "R"),
			Vector3(0.34 * side, 1.18, -0.34),
			Vector3(0.14, 0.78, 0.06),
			dark.lightened(0.25),
			Vector3(0.35, 0.0, 0.30 * side)
		)


func _build_bram(accent: Color, dark: Color) -> void:
	# Ombros largos, chifres curtos, placa dorsal e escudo: massa de tanque.
	_add_box("BramShoulderL", Vector3(-0.62, 1.68, 0.0), Vector3(0.58, 0.34, 0.62), dark, Vector3(0.0, 0.0, 0.16))
	_add_box("BramShoulderR", Vector3(0.62, 1.68, 0.0), Vector3(0.58, 0.34, 0.62), dark, Vector3(0.0, 0.0, -0.16))
	_add_box("BramShoulderTrimL", Vector3(-0.62, 1.88, 0.0), Vector3(0.62, 0.10, 0.66), accent)
	_add_box("BramShoulderTrimR", Vector3(0.62, 1.88, 0.0), Vector3(0.62, 0.10, 0.66), accent)
	for side in [-1.0, 1.0]:
		_add_prism(
			"BramHorn%s" % ("L" if side < 0.0 else "R"),
			Vector3(0.34 * side, 2.12, -0.02),
			Vector3(0.18, 0.52, 0.18),
			accent,
			Vector3(0.0, 0.0, -0.72 * side)
		)
	_add_box("BramBackPlate", Vector3(0.0, 1.42, -0.38), Vector3(0.78, 0.95, 0.16), dark, Vector3(0.08, 0.0, 0.0))
	var shield := _add_box("BramShield", Vector3(-0.82, 1.30, 0.22), Vector3(0.16, 1.05, 0.78), accent, Vector3(0.0, 0.28, 0.0))
	_add_box("BramShieldCore", Vector3(-0.92, 1.30, 0.22), Vector3(0.08, 0.42, 0.42), Color(1.0, 0.90, 0.55), Vector3(0.0, 0.28, 0.0), shield.get_parent())
	_register_float(shield, 0.035, 1.5, 0.0)


func _build_weapon(weapon: Dictionary) -> void:
	var color: Color = weapon.get("color", Color(0.35, 0.90, 1.0))
	var dark := color.darkened(0.58)
	match weapon_id:
		"scatter":
			_add_box("WeaponScatterBody", Vector3.ZERO, Vector3(0.30, 0.30, 0.62), dark, Vector3.ZERO, _weapon_root)
			for offset in [-0.18, 0.0, 0.18]:
				_add_box("WeaponScatterBarrel", Vector3(offset, 0.05, 0.48), Vector3(0.11, 0.11, 0.58), color, Vector3(0.0, offset * 1.4, 0.0), _weapon_root)
		"rapid":
			_add_box("WeaponRapidBody", Vector3.ZERO, Vector3(0.24, 0.24, 0.78), dark, Vector3.ZERO, _weapon_root)
			for offset in [-0.13, 0.13]:
				_add_box("WeaponRapidBarrel", Vector3(offset, 0.08, 0.52), Vector3(0.09, 0.09, 0.72), color, Vector3.ZERO, _weapon_root)
			_add_prism("WeaponRapidFin", Vector3(0.0, 0.28, -0.18), Vector3(0.30, 0.34, 0.12), color, Vector3.ZERO, _weapon_root)
		"lance":
			_add_box("WeaponLanceShaft", Vector3(0.0, 0.0, 0.05), Vector3(0.09, 0.09, 1.55), dark, Vector3.ZERO, _weapon_root)
			_add_prism("WeaponLanceTip", Vector3(0.0, 0.0, 0.98), Vector3(0.30, 0.30, 0.62), color, Vector3(PI * 0.5, 0.0, 0.0), _weapon_root)
			var ring := _add_torus("WeaponLanceRing", Vector3(0.0, 0.0, -0.45), 0.20, 0.29, color, _weapon_root)
			ring.rotation.x = PI * 0.5
		"orb":
			_add_sphere("WeaponOrbCore", Vector3.ZERO, 0.34, color, _weapon_root)
			var ring_a := _add_torus("WeaponOrbRingA", Vector3.ZERO, 0.43, 0.52, dark.lightened(0.25), _weapon_root)
			ring_a.rotation.x = PI * 0.5
			var ring_b := _add_torus("WeaponOrbRingB", Vector3.ZERO, 0.43, 0.52, color, _weapon_root)
			ring_b.rotation.y = PI * 0.5
		"summoning_whip":
			_add_box("WeaponWhipGrip", Vector3(0.0, -0.05, -0.10), Vector3(0.13, 0.13, 0.55), dark, Vector3.ZERO, _weapon_root)
			var coil := _add_torus("WeaponWhipCoil", Vector3(0.0, 0.08, 0.42), 0.20, 0.30, color, _weapon_root)
			coil.rotation.x = PI * 0.5
			var coil_b := _add_torus("WeaponWhipCoilB", Vector3(0.0, 0.08, 0.42), 0.11, 0.19, color.lightened(0.3), _weapon_root)
			coil_b.rotation.y = PI * 0.5
			_add_prism("WeaponWhipTip", Vector3(0.0, 0.22, 0.78), Vector3(0.20, 0.44, 0.20), color, Vector3(PI * 0.5, 0.0, 0.0), _weapon_root)
			_add_sphere("WeaponWhipCore", Vector3(0.0, 0.08, 0.42), 0.13, color.lightened(0.45), _weapon_root)
		_:
			_add_prism("WeaponBoltCrystal", Vector3(0.0, 0.05, 0.22), Vector3(0.34, 0.72, 0.34), color, Vector3(PI * 0.5, 0.0, 0.0), _weapon_root)
			_add_box("WeaponBoltGrip", Vector3(0.0, -0.05, -0.28), Vector3(0.16, 0.16, 0.48), dark, Vector3.ZERO, _weapon_root)


func _register_float(part: Node3D, amplitude: float, speed: float, spin: float = 0.0) -> void:
	_float_parts.append(part)
	_base_positions[part.get_instance_id()] = {
		"position": part.position,
		"amplitude": amplitude,
		"speed": speed,
		"spin": spin,
		"phase": randf() * TAU,
	}


func _material(color: Color, energy: float = 1.15) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.38
	mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_OUTLINE
	mat.stencil_color = _outline_color
	mat.stencil_outline_thickness = 0.012
	return mat


func _finish(part: MeshInstance3D, part_name: String, pos: Vector3, color: Color, rot: Vector3, parent: Node) -> MeshInstance3D:
	part.name = part_name
	part.position = pos
	part.rotation = rot
	part.material_override = _material(color)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(part)
	return part


func _add_box(part_name: String, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	return _finish(part, part_name, pos, color, rot, parent)


func _add_prism(part_name: String, pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO, parent: Node = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = size
	part.mesh = mesh
	return _finish(part, part_name, pos, color, rot, parent)


func _add_sphere(part_name: String, pos: Vector3, radius: float, color: Color, parent: Node = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 18
	mesh.rings = 10
	part.mesh = mesh
	return _finish(part, part_name, pos, color, Vector3.ZERO, parent)


func _add_torus(part_name: String, pos: Vector3, inner: float, outer: float, color: Color, parent: Node = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 28
	mesh.ring_segments = 8
	part.mesh = mesh
	return _finish(part, part_name, pos, color, Vector3.ZERO, parent)
