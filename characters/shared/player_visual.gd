extends Node

@export var outline_enabled: bool = true
@export var outline_color: Color = Color(0.45, 0.95, 1.0, 1.0)
@export_range(0.002, 0.08, 0.002) var outline_thickness: float = 0.024

@export_group("Locomotion Feel")
## O modelo não tem idle e walk/run vêm sem loop. Estes valores amarram o
## ciclo à velocidade real para o pé acompanhar o deslocamento.
@export var walk_animation_speed: float = 1.35
@export var run_animation_speed: float = 1.18
@export var animation_blend_time: float = 0.14
@export var max_lean_pitch: float = 0.10
@export var max_lean_roll: float = 0.12
@export var idle_bob_amount: float = 0.018

@onready var visual_root: Node3D = $"../Visual"
@onready var animation_player: AnimationPlayer = _find_animation_player(visual_root)
@onready var footstep_particles: GPUParticles3D = $"../FootstepParticles"
@onready var dash_particles: GPUParticles3D = $"../DashParticles"

var jump_animation_playing := false
var _footstep_distance: float = 0.0
var _current_animation: String = ""
var _previous_velocity := Vector3.ZERO
var _lean_pitch: float = 0.0
var _lean_roll: float = 0.0
var _squash: float = 0.0
var _squash_velocity: float = 0.0
var _idle_time: float = 0.0
var _base_visual_position := Vector3.ZERO


func _ready() -> void:
	_base_visual_position = visual_root.position
	_configure_locomotion_loops()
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
	_current_animation = ""
	play_animation("jump", 0.06)
	if animation_player != null and animation_player.has_animation("jump"):
		animation_player.speed_scale = 1.35
		# Pula o início parado da animação importada; o arco físico dura
		# menos que os 2,2s originais.
		animation_player.seek(0.14, true)
	jump_animation_playing = true


func play_animation(animation_name: String, blend_time: float = -1.0) -> void:
	if animation_player == null or not animation_player.has_animation(animation_name):
		return
	if _current_animation == animation_name and animation_player.is_playing():
		return
	_current_animation = animation_name
	animation_player.play(animation_name, animation_blend_time if blend_time < 0.0 else blend_time)


func on_takeoff(strength: float = 1.0) -> void:
	# Stretch curto para cima; a colisão não se move.
	_squash_velocity -= 2.4 * strength


func on_land(impact_speed: float) -> void:
	jump_animation_playing = false
	_current_animation = ""
	# Queda normal do pulo (~10-11 m/s) achata pouco; queda longa, mais.
	_squash_velocity += clampf(1.8 + impact_speed * 0.28, 2.4, 6.2)


func update_locomotion(
	velocity: Vector3,
	move_speed: float,
	on_floor: bool,
	delta: float = 0.016
) -> void:
	_update_body_feel(velocity, on_floor, delta)
	if jump_animation_playing and on_floor:
		jump_animation_playing = false
		_current_animation = ""
	if animation_player == null:
		_previous_velocity = velocity
		return
	if jump_animation_playing:
		_previous_velocity = velocity
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if not on_floor:
		# Queda longa sem pulo (sair de plataforma) não congela em walk.
		if velocity.y < -2.5:
			play_animation("jump", 0.10)
			animation_player.speed_scale = 0.85
			jump_animation_playing = true
	elif horiz_speed > move_speed + 1.2 and animation_player.has_animation("run"):
		play_animation("run")
		animation_player.speed_scale = clampf(
			run_animation_speed * horiz_speed / maxf(move_speed * 1.77, 0.1),
			0.72,
			1.55
		)
	elif horiz_speed > 0.35:
		play_animation("walk")
		animation_player.speed_scale = clampf(
			walk_animation_speed * horiz_speed / maxf(move_speed, 0.1),
			0.45,
			1.65
		)
	elif _current_animation != "":
		# Sem idle no modelo: volta à pose inicial com blend curto e deixa
		# o bob procedural mostrar que o personagem continua vivo.
		_current_animation = ""
		if animation_player.has_animation("walk"):
			animation_player.play("walk", animation_blend_time)
			animation_player.seek(0.0, true)
			animation_player.pause()
		else:
			animation_player.stop()
		animation_player.speed_scale = 1.0
	_previous_velocity = velocity


func emit_footstep_puff(strength: float = 1.0) -> void:
	footstep_particles.amount_ratio = clampf(strength, 0.35, 1.8)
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
		# Poeira por distância percorrida, não por relógio fixo: acelerar,
		# frear e hazard não descolam o passo do chão.
		_footstep_distance += horizontal_speed * delta
		var stride := 3.35 if horizontal_speed > sprint_speed * 0.8 else 2.25
		if _footstep_distance >= stride:
			_footstep_distance = fmod(_footstep_distance, stride)
			emit_footstep_puff(clampf(0.55 + horizontal_speed / sprint_speed * 0.45, 0.55, 1.0))
	else:
		_footstep_distance = minf(_footstep_distance, 1.4)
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


func _configure_locomotion_loops() -> void:
	if animation_player == null:
		return
	# Duplica antes de alterar para não mexer no recurso importado
	# compartilhado. Sem loop, walk/run terminavam e o corpo deslizava.
	for animation_name in ["walk", "run"]:
		if not animation_player.has_animation(animation_name):
			continue
		var animation := animation_player.get_animation(animation_name)
		if animation == null or animation.loop_mode != Animation.LOOP_NONE:
			continue
		var looping := animation.duplicate() as Animation
		looping.loop_mode = Animation.LOOP_LINEAR
		var library_name := ""
		for candidate in animation_player.get_animation_library_list():
			var library := animation_player.get_animation_library(candidate)
			if library != null and library.has_animation(animation_name):
				library_name = candidate
				break
		var target_library := animation_player.get_animation_library(library_name)
		if target_library != null:
			target_library.remove_animation(animation_name)
			target_library.add_animation(animation_name, looping)


func _update_body_feel(velocity: Vector3, on_floor: bool, delta: float) -> void:
	if delta <= 0.0:
		return
	var acceleration := (velocity - _previous_velocity) / delta
	acceleration.y = 0.0
	if acceleration.length() > 90.0:
		acceleration = acceleration.normalized() * 90.0
	var facing := visual_root.rotation.y
	var forward := Vector3(sin(facing), 0.0, cos(facing))
	var right := Vector3(forward.z, 0.0, -forward.x)
	var target_pitch := clampf(acceleration.dot(forward) * 0.0045, -max_lean_pitch, max_lean_pitch)
	var target_roll := clampf(-acceleration.dot(right) * 0.0055, -max_lean_roll, max_lean_roll)
	if not on_floor:
		target_pitch *= 0.45
		target_roll *= 0.45
	var lean_weight := 1.0 - exp(-10.0 * delta)
	_lean_pitch = lerpf(_lean_pitch, target_pitch, lean_weight)
	_lean_roll = lerpf(_lean_roll, target_roll, lean_weight)
	visual_root.rotation.x = _lean_pitch
	visual_root.rotation.z = _lean_roll

	# Mola amortecida do squash/stretch; volta sozinha sem travar a pose.
	var spring_acceleration := -_squash * 180.0 - _squash_velocity * 16.0
	_squash_velocity += spring_acceleration * delta
	_squash = clampf(_squash + _squash_velocity * delta, -0.10, 0.22)
	visual_root.scale = Vector3(
		1.0 + _squash * 0.55,
		1.0 - _squash,
		1.0 + _squash * 0.55
	)

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if on_floor and horizontal_speed <= 0.35:
		_idle_time += delta
		visual_root.position.y = _base_visual_position.y + sin(_idle_time * 2.1) * idle_bob_amount
	else:
		_idle_time = 0.0
		visual_root.position.y = lerpf(visual_root.position.y, _base_visual_position.y, lean_weight)


func _find_animation_player(root: Node) -> AnimationPlayer:
	for child in root.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null
