extends CharacterBody3D

signal hp_changed(current_hp: float, max_hp: float)
signal player_defeated

@export var move_speed: float = 6.5
@export var sprint_speed: float = 11.5
@export var acceleration: float = 22.0
@export var air_acceleration: float = 12.0
@export var jump_velocity: float = 7.5
@export var double_jump_velocity: float = 7.5
@export var max_air_jumps: int = 1
@export var turn_speed: float = 10.0
@export var camera_sensitivity: float = 0.003
@export var camera_min_pitch: float = -0.85
@export var camera_max_pitch: float = 0.35
@export var camera_zoom_step: float = 1.0
@export var camera_min_distance: float = 2.5
@export var camera_max_distance: float = 20.0

@export_group("Wall Jump")
@export var wall_jump_vertical: float = 8.4
@export var wall_jump_horizontal: float = 10.5
@export var wall_slide_max_fall: float = 3.5
@export var wall_coyote_time: float = 0.14
@export var wall_jump_lock_time: float = 0.16

@export_group("Visual")
@export var outline_enabled: bool = true
@export var outline_color: Color = Color(0.45, 0.95, 1.0, 1.0)
@export_range(0.002, 0.08, 0.002) var outline_thickness: float = 0.016

@export_group("Combat & Dash")
@export var max_hp: float = 100.0
@export var invulnerability_duration: float = 0.65
@export var dash_speed: float = 20.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.6
@export var attack_cooldown: float = 0.2
@export var attack_damage: float = 35.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
@onready var visual: Node3D = $Visual
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var animation_player: AnimationPlayer = _find_animation_player(visual)
@onready var footstep_particles: GPUParticles3D = $FootstepParticles
@onready var dash_particles: GPUParticles3D = $DashParticles
var jump_animation_playing := false

var current_hp: float = 100.0
var fly_mode: bool = false
var fly_speed: float = 22.0
var god_mode: bool = false
var _invuln_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: Vector3 = Vector3.FORWARD
var _attack_timer: float = 0.0
var _wall_coyote_timer: float = 0.0
var _wall_jump_lock_timer: float = 0.0
var _last_wall_normal: Vector3 = Vector3.ZERO
var _is_sprinting: bool = false
var _air_jumps_left: int = 1
var _footstep_timer: float = 0.12


func _ready() -> void:
	add_to_group("player")
	current_hp = max_hp
	_register_action("move_left", [KEY_A, KEY_LEFT])
	_register_action("move_right", [KEY_D, KEY_RIGHT])
	_register_action("move_forward", [KEY_W, KEY_UP])
	_register_action("move_back", [KEY_S, KEY_DOWN])
	_register_action("jump", [KEY_SPACE])
	_register_action("dash", [KEY_SHIFT])
	_register_action("fly_down", [KEY_CTRL, KEY_C])
	_register_mouse_action("primary_attack", MOUSE_BUTTON_LEFT)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_stencil_outline()
	hp_changed.emit(current_hp, max_hp)


func reset_health() -> void:
	current_hp = max_hp
	_invuln_timer = 0.0
	hp_changed.emit(current_hp, max_hp)


func take_damage(amount: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	if god_mode or _invuln_timer > 0.0 or _dash_timer > 0.0 or current_hp <= 0.0:
		return
	current_hp = maxf(0.0, current_hp - amount)
	_invuln_timer = invulnerability_duration
	hp_changed.emit(current_hp, max_hp)

	var away := global_position - source_pos
	away.y = 0.0
	if away.length_squared() > 0.01:
		velocity += away.normalized() * 8.0

	if current_hp <= 0.0:
		player_defeated.emit()


func _register_action(action_name: String, keycodes: Array[int]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for keycode in keycodes:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		if not InputMap.action_has_event(action_name, event):
			InputMap.action_add_event(action_name, event)


func _register_mouse_action(action_name: String, button_index: MouseButton) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	if not InputMap.action_has_event(action_name, event):
		InputMap.action_add_event(action_name, event)


func _physics_process(delta: float) -> void:
	_invuln_timer = maxf(0.0, _invuln_timer - delta)
	_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_wall_coyote_timer = maxf(0.0, _wall_coyote_timer - delta)
	_wall_jump_lock_timer = maxf(0.0, _wall_jump_lock_timer - delta)

	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, camera_pivot.rotation.y)

	if fly_mode:
		_process_fly_movement(direction, delta)
		return

	var on_floor := is_on_floor()
	if on_floor:
		_air_jumps_left = max_air_jumps

	var on_wall := is_on_wall() and not on_floor
	if on_wall:
		var wn := get_wall_normal()
		wn.y = 0.0
		if wn.length_squared() > 0.01:
			_last_wall_normal = wn.normalized()
			_wall_coyote_timer = wall_coyote_time

	if not on_floor:
		velocity.y -= gravity * delta
		if on_wall and velocity.y < -wall_slide_max_fall:
			velocity.y = -wall_slide_max_fall

	if Input.is_action_just_pressed("jump"):
		if on_floor:
			velocity.y = jump_velocity
			_emit_footstep_puff()
			_play_animation("jump")
			jump_animation_playing = true
		elif _wall_coyote_timer > 0.0:
			_perform_wall_jump()
		elif _air_jumps_left > 0:
			_perform_double_jump(direction)

	if Input.is_action_just_pressed("dash") and _dash_cooldown_timer <= 0.0:
		_start_dash(direction)

	_is_sprinting = Input.is_action_pressed("dash") and direction.length_squared() > 0.01 and _dash_timer <= 0.0

	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_direction.x * dash_speed
		velocity.z = _dash_direction.z * dash_speed
	elif _wall_jump_lock_timer <= 0.0:
		var top_speed := sprint_speed if _is_sprinting else move_speed
		var accel := acceleration if on_floor else air_acceleration
		var target_velocity := direction * top_speed
		velocity.x = move_toward(velocity.x, target_velocity.x, accel * delta)
		velocity.z = move_toward(velocity.z, target_velocity.z, accel * delta)

	if direction.length_squared() > 0.01 and _wall_jump_lock_timer <= 0.0:
		var target_angle := atan2(direction.x, direction.z)
		visual.rotation.y = rotate_toward(visual.rotation.y, target_angle, turn_speed * delta)

	if Input.is_action_pressed("primary_attack") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _attack_timer <= 0.0:
		_fire_primary_attack()

	move_and_slide()
	if not on_floor and is_on_floor():
		_emit_footstep_puff()
	_update_movement_particles(delta, on_floor)
	if _dash_timer <= 0.0 and dash_particles.emitting:
		dash_particles.emitting = false

	if jump_animation_playing and is_on_floor():
		jump_animation_playing = false
	_update_locomotion_animation()


func _process_fly_movement(direction: Vector3, delta: float) -> void:
	var vertical := 0.0
	if Input.is_action_pressed("jump"):
		vertical += 1.0
	if Input.is_action_pressed("fly_down"):
		vertical -= 1.0

	var speed := fly_speed * (1.8 if Input.is_action_pressed("dash") else 1.0)
	var target_vel := direction * speed + Vector3(0.0, vertical * speed, 0.0)
	velocity = velocity.move_toward(target_vel, acceleration * 2.5 * delta)

	if direction.length_squared() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		visual.rotation.y = rotate_toward(visual.rotation.y, target_angle, turn_speed * delta)

	if Input.is_action_pressed("primary_attack") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _attack_timer <= 0.0:
		_fire_primary_attack()

	move_and_slide()


func _perform_double_jump(move_dir: Vector3) -> void:
	_air_jumps_left -= 1
	_dash_timer = 0.0
	_wall_jump_lock_timer = 0.0
	velocity.y = double_jump_velocity
	_emit_footstep_puff()
	if move_dir.length_squared() > 0.01:
		var air_speed := sprint_speed if Input.is_action_pressed("dash") else move_speed
		velocity.x = move_dir.x * air_speed
		velocity.z = move_dir.z * air_speed
		visual.rotation.y = atan2(move_dir.x, move_dir.z)
	if animation_player != null:
		animation_player.stop()
	_play_animation("jump")
	jump_animation_playing = true


func _perform_wall_jump() -> void:
	_wall_coyote_timer = 0.0
	_wall_jump_lock_timer = wall_jump_lock_time
	_dash_timer = 0.0
	velocity.y = wall_jump_vertical
	_emit_footstep_puff()
	velocity.x = _last_wall_normal.x * wall_jump_horizontal
	velocity.z = _last_wall_normal.z * wall_jump_horizontal
	visual.rotation.y = atan2(_last_wall_normal.x, _last_wall_normal.z)
	_play_animation("jump")
	jump_animation_playing = true


func _start_dash(move_dir: Vector3) -> void:
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	if move_dir.length_squared() > 0.01:
		_dash_direction = move_dir.normalized()
	else:
		_dash_direction = Vector3(sin(visual.rotation.y), 0.0, cos(visual.rotation.y)).normalized()
	var trail_material := dash_particles.process_material as ParticleProcessMaterial
	if trail_material != null:
		trail_material.direction = -_dash_direction
	dash_particles.restart()
	dash_particles.emitting = true


func _emit_footstep_puff() -> void:
	footstep_particles.restart()
	footstep_particles.emitting = true


func _update_movement_particles(delta: float, was_on_floor: bool) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	if was_on_floor and horizontal_speed > 1.0 and _dash_timer <= 0.0:
		_footstep_timer -= delta
		if _footstep_timer <= 0.0:
			_emit_footstep_puff()
			_footstep_timer = 0.3 if horizontal_speed > sprint_speed * 0.8 else 0.46
	else:
		_footstep_timer = minf(_footstep_timer, 0.1)


func _fire_primary_attack() -> void:
	_attack_timer = attack_cooldown
	var cam_origin := camera.global_position
	var cam_dir := -camera.global_transform.basis.z
	var aim_target := cam_origin + cam_dir * 65.0

	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(cam_origin, aim_target)
	query.exclude = [get_rid()]
	query.collide_with_areas = true
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty():
		aim_target = hit.position

	var spawn_pos := global_position + Vector3(0.0, 1.25, 0.0)
	var bolt := PlayerBolt.new()
	get_parent().add_child(bolt)
	bolt.setup(spawn_pos, aim_target, attack_damage)

	var flat_aim := Vector3(aim_target.x - spawn_pos.x, 0.0, aim_target.z - spawn_pos.z)
	if flat_aim.length_squared() > 0.01 and velocity.length_squared() < 0.25:
		visual.rotation.y = atan2(flat_aim.x, flat_aim.z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_pivot.rotation.y -= event.relative.x * camera_sensitivity
		camera_pivot.rotation.x = clampf(
			camera_pivot.rotation.x - event.relative.y * camera_sensitivity,
			camera_min_pitch,
			camera_max_pitch
		)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_arm.spring_length = maxf(camera_min_distance, camera_arm.spring_length - camera_zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_arm.spring_length = minf(camera_max_distance, camera_arm.spring_length + camera_zoom_step)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _find_animation_player(root: Node) -> AnimationPlayer:
	for child in root.find_children("*", "AnimationPlayer", true, false):
		return child as AnimationPlayer
	return null


func _play_animation(animation_name: String) -> void:
	if animation_player != null and animation_player.has_animation(animation_name):
		animation_player.play(animation_name)


func _update_locomotion_animation() -> void:
	if jump_animation_playing or animation_player == null:
		return
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	if horiz_speed > move_speed + 1.2 and animation_player.has_animation("run"):
		_play_animation("run")
	elif horiz_speed > 0.2:
		_play_animation("walk")
	elif animation_player.is_playing():
		animation_player.stop()


func _apply_stencil_outline() -> void:
	if not outline_enabled or visual == null:
		return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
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
