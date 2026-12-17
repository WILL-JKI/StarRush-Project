extends Area3D
class_name SerpentProjectile

@export var speed: float = 20.0
@export var damage: float = 12.0
@export var lifetime: float = 4.5

var direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0


func _ready() -> void:
	add_to_group("boss_projectile")
	body_entered.connect(_on_body_entered)
	_build_visual()


func setup(spawn_position: Vector3, target_position: Vector3, proj_speed: float = 20.0, proj_damage: float = 12.0) -> void:
	global_position = spawn_position
	speed = proj_speed
	damage = proj_damage
	var delta_pos := target_position - spawn_position
	direction = delta_pos.normalized() if delta_pos.length_squared() > 0.001 else Vector3.FORWARD


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime or global_position.y < -0.5:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(damage, global_position)
		queue_free()
	elif body is StaticBody3D:
		queue_free()


func _build_visual() -> void:
	var shape := CollisionShape3D.new()
	var sphere_shape := SphereShape3D.new()
	sphere_shape.radius = 0.42
	shape.shape = sphere_shape
	add_child(shape)

	var mesh_instance := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = 0.42
	sphere_mesh.height = 0.84
	sphere_mesh.radial_segments = 12
	sphere_mesh.rings = 6

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.15, 0.08)
	mat.emission_energy_multiplier = 4.0
	mat.roughness = 0.2

	mesh_instance.mesh = sphere_mesh
	mesh_instance.material_override = mat
	add_child(mesh_instance)
