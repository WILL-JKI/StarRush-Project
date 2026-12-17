extends Node

@export var attack_cooldown: float = 0.2
@export var attack_damage: float = 35.0
@export var projectile_speed: float = 48.0

## Bônus temporário de zona do terreno (ex.: Círculos do Compasso).
var environment_damage_multiplier: float = 1.0
var environment_cooldown_multiplier: float = 1.0
var _attack_timer: float = 0.0


func tick(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)


func can_fire() -> bool:
	return _attack_timer <= 0.0


func try_fire(body: CharacterBody3D, camera: Camera3D, visual_root: Node3D) -> bool:
	if not can_fire():
		return false

	_attack_timer = attack_cooldown * clampf(environment_cooldown_multiplier, 0.45, 1.6)
	var cam_origin := camera.global_position
	var cam_dir := -camera.global_transform.basis.z
	var aim_target := cam_origin + cam_dir * 65.0

	var space_state := body.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam_origin, aim_target)
	query.exclude = [body.get_rid()]
	query.collide_with_areas = true
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		aim_target = hit.position

	var spawn_pos := body.global_position + Vector3(0.0, 1.25, 0.0)
	var bolt := PlayerBolt.new()
	body.get_parent().add_child(bolt)
	bolt.setup(spawn_pos, aim_target, attack_damage * clampf(environment_damage_multiplier, 0.35, 2.0), projectile_speed)

	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "shoot", randf_range(0.94, 1.06))
	var flat_aim := Vector3(aim_target.x - spawn_pos.x, 0.0, aim_target.z - spawn_pos.z)
	if flat_aim.length_squared() > 0.01 and body.velocity.length_squared() < 0.25:
		visual_root.rotation.y = atan2(flat_aim.x, flat_aim.z)
	return true
