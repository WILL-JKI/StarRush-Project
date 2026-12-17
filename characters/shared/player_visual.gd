extends Node

@export var outline_enabled: bool = true
@export var outline_color: Color = Color(0.45, 0.95, 1.0, 1.0)
@export_range(0.002, 0.08, 0.002) var outline_thickness: float = 0.016

@onready var visual_root: Node3D = $"../Visual"
@onready var animation_player: AnimationPlayer = _find_animation_player(visual_root)
@onready var footstep_particles: GPUParticles3D = $"../FootstepParticles"
@onready var dash_particles: GPUParticles3D = $"../DashParticles"

var jump_animation_playing := false
var _footstep_timer: float = 0.12


func _ready() -> void:
	apply_stencil_outline()


func face_toward(target_angle: float, turn_speed: float, delta: float) -> void:
	visual_root.rotation.y = rotate_toward(
		visual_root.rotation.y,
		target_angle,
		turn_speed * delta
	)


func set_facing(target_angle: float) -> void:
	visual_root.rotation.y = target_angle


func get_facing() -> float:
	return visual_root.rotation.y


func play_jump(stop_current: bool = false) -> void:
	if stop_current and animation_player != null:
		animation_player.stop()
	play_animation("jump")
	jump_animation_playing = true


func play_animation(animation_name: String) -> void:
	if animation_player != null and animation_player.has_animation(animation_name):
		animation_player.play(animation_name)


func update_locomotion(velocity: Vector3, move_speed: float, on_floor: bool) -> void:
	if jump_animation_playing and on_floor:
		jump_animation_playing = false
	if jump_animation_playing or animation_player == null:
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if horiz_speed > move_speed + 1.2 and animation_player.has_animation("run"):
		play_animation("run")
	elif horiz_speed > 0.2:
		play_animation("walk")
	elif animation_player.is_playing():
		animation_player.stop()


func emit_footstep_puff() -> void:
	footstep_particles.restart()
	footstep_particles.emitting = true


func start_dash_particles(dash_direction: Vector3) -> void:
	var trail_material := dash_particles.process_material as ParticleProcessMaterial
	if trail_material != null:
		trail_material.direction = -dash_direction
	dash_particles.restart()
	dash_particles.emitting = true


func update_movement_particles(
	delta: float,
	was_on_floor: bool,
	velocity: Vector3,
	dash_timer: float,
	sprint_speed: float
) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if was_on_floor and horizontal_speed > 1.0 and dash_timer <= 0.0:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			emit_footstep_puff()
			_footstep_timer = 0.3 if horizontal_speed > sprint_speed * 0.8 else 0.46
	else:
		_footstep_timer = minf(_footstep_timer, 0.1)
	if dash_timer <= 0.0 and dash_particles.emitting:
		dash_particles.emitting = false


func apply_stencil_outline() -> void:
	if not outline_enabled or visual_root == null:
		return
	for child in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh == null:
			continue
		for surf_idx in range(mi.mesh.get_surface_count()):
			var base_mat := mi.get_active_material(surf_idx)
			if base_mat is BaseMaterial3D:
				var outlined := base_mat.duplicate() as BaseMaterial3D
				outlined.stencil_mode = BaseMaterial3D.STENCIL_MODE_OUTLINE
				outlined.stencil_color = outline_color
				outlined.stencil_outline_thickness = outline_thickness
				mi.set_surface_override_material(surf_idx, outlined)


func _find_animation_player(root: Node) -> AnimationPlayer:
	for child in root.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null
