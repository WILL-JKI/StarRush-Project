extends Area3D
class_name PlayerBolt

@export var speed: float = 48.0
@export var damage: float = 35.0
@export var lifetime: float = 2.0

var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0


func _ready() -> void:
	area_entered.connect(_on_area_entered)
	body_entered.connect(_on_body_entered)
	_build_visual()


func setup(spawn_pos: Vector3, target_pos: Vector3, bolt_damage: float = 35.0, bolt_speed: float = 48.0) -> void:
	global_position = spawn_pos
	damage = bolt_damage
	speed = maxf(1.0, bolt_speed)
	var delta_pos := target_pos - spawn_pos
	direction = delta_pos.normalized() if delta_pos.length_squared() > 0.001 else Vector3.FORWARD


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_area_entered(area: Area3D) -> void:
	# Contrato genérico de dano: bosses usam boss_hurtbox/boss_ref e os
	# monstros da run usam damageable/damageable_ref; ambos recebem
	# take_damage(damage, hit_pos, segment_node).
	if area.is_in_group("boss_hurtbox"):
		var boss: Node = area.get_meta("boss_ref", null)
		var seg: Node3D = area.get_meta("segment_node", null)
		if boss != null and boss.has_method("take_damage"):
			boss.take_damage(damage, global_position, seg)
			_feedback(true)
			queue_free()
	elif area.is_in_group("damageable"):
		var target: Node = area.get_meta("damageable_ref", null)
		var seg: Node3D = area.get_meta("segment_node", null)
		if target != null and target.has_method("take_damage"):
			target.take_damage(damage, global_position, seg)
			_feedback(false)
			queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body is StaticBody3D:
		queue_free()


func _build_visual() -> void:
	var shape := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.35
	shape.shape = sphere_shape
	add_child(shape)

	var mesh_instance := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.22
	sphere_mesh.height = 0.44
	sphere_mesh.radial_segments = 10
	sphere_mesh.rings = 5

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.92, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.85, 1.0)
	mat.emission_energy_multiplier = 4.5
	mat.roughness = 0.15

	mesh_instance.mesh = sphere_mesh
	mesh_instance.material_override = mat
	add_child(mesh_instance)


func _feedback(is_boss: bool) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "hit", randf_range(0.92, 1.08))
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("damage_number", global_position, damage,
			Color(1.0, 0.82, 0.35) if is_boss else Color.WHITE, is_boss)
		polish.call("burst", global_position,
			Color(1.0, 0.75, 0.35) if is_boss else Color(0.55, 0.92, 1.0), 0.55)
		if is_boss:
			polish.call("hitstop", 0.035, 0.12)
