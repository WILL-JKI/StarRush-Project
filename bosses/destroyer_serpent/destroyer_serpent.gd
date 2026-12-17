extends Node3D
class_name DestroyerSerpent

signal health_changed(current_hp: float, max_hp: float)
signal defeated
signal state_changed(state_name: String)
signal phase_changed(phase: int)

enum State {
	UNDERGROUND_APPROACH,
	AERIAL_ARC,
	COIL_SWEEP,
	SKY_LASER,
	ENCIRCLE_TRAP,
	MULTI_BREACH_SLAM,
	METEOR_BARRAGE,
	PHASE_TRANSITION,
	DEFEATED,
}

@export_group("Structure")
@export var segment_count: int = 76
@export var segment_spacing: float = 1.75
@export var body_radius: float = 1.25

@export_group("Combat")
@export var max_hp: float = 2400.0
@export var contact_damage: float = 18.0
@export var projectile_damage: float = 12.0
@export var projectile_speed: float = 24.0
@export var projectile_interval: float = 0.8
@export var laser_damage: float = 22.0
@export var laser_track_speed: float = 11.5

@export_group("Movement")
@export var base_speed: float = 28.0
@export var charge_speed: float = 36.0
@export var turn_speed: float = 2.8
@export var arena_bounds: float = 58.0

@export_group("Phase 2")
@export var phase2_hp_threshold: float = 0.10
@export var phase2_scale_multiplier: float = 2.0
@export var phase2_transition_duration: float = 1.2
@export var phase2_speed_multiplier: float = 1.18

var current_hp: float = 2400.0
var _phase: int = 1
var _size_scale: float = 1.0
var _transition_start_hp: float = 0.0
var _state: State = State.UNDERGROUND_APPROACH
var _last_attack: State = State.AERIAL_ARC
var _state_timer: float = 0.0
var _fire_timer: float = 0.0
var _arc_phase: int = 0
var _sub_phase: int = 0
var _slam_remaining: int = 0
var _breach_point: Vector3 = Vector3.ZERO
var _apex_point: Vector3 = Vector3.ZERO
var _dive_point: Vector3 = Vector3.ZERO
var _sweep_angle: float = 0.0
var _sweep_dir: float = 1.0
var _encircle_radius: float = 28.0
var _laser_vantage: Vector3 = Vector3.ZERO
var _laser_target: Vector3 = Vector3.ZERO

var _head_pos: Vector3 = Vector3(0.0, -14.0, -48.0)
var _head_forward: Vector3 = Vector3.FORWARD
var _path_points: Array[Vector3] = []
var _segments: Array[Node3D] = []
var _segment_cores: Array[Array] = []
var _flash_timers: Dictionary = {}

var _armor_dark_mat: StandardMaterial3D
var _armor_trim_mat: StandardMaterial3D
var _core_mat: Material
var _hit_flash_mat: StandardMaterial3D
var _telegraph_mat: StandardMaterial3D
var _laser_aim_mat: StandardMaterial3D
var _laser_fire_mat: StandardMaterial3D
var _laser_core_mat: StandardMaterial3D

var _telegraph_ring: MeshInstance3D
var _laser_root: Node3D
var _laser_aim_mesh: MeshInstance3D
var _laser_outer_mesh: MeshInstance3D
var _laser_core_mesh: MeshInstance3D
var _laser_impact_ring: MeshInstance3D
var _segments_root: Node3D
var _target_player: Node3D


func _ready() -> void:
	add_to_group("boss")
	current_hp = max_hp
	_init_materials()
	_build_telegraph_ring()
	_build_laser_visuals()
	_build_serpent()
	_apply_phase_visuals(1)
	_reset_serpent_pose()
	_find_player()
	_enter_state(State.UNDERGROUND_APPROACH)
	phase_changed.emit(_phase)
	health_changed.emit(current_hp, max_hp)


func reset_boss() -> void:
	_phase = 1
	_size_scale = 1.0
	current_hp = max_hp
	_flash_timers.clear()
	_hide_telegraphs()
	for cores in _segment_cores:
		for core_mesh in cores:
			(core_mesh as MeshInstance3D).material_override = null
	for seg in _segments:
		seg.visible = true
		seg.scale = Vector3.ONE
	_apply_phase_visuals(1)
	_reset_serpent_pose()
	_enter_state(State.UNDERGROUND_APPROACH)
	phase_changed.emit(_phase)
	health_changed.emit(current_hp, max_hp)


func take_damage(amount: float, _hit_pos: Vector3 = Vector3.ZERO, hit_segment: Node3D = null) -> void:
	if _state == State.DEFEATED or _state == State.PHASE_TRANSITION:
		return
	current_hp = maxf(0.0, current_hp - amount)
	health_changed.emit(current_hp, max_hp)

	if hit_segment != null:
		var idx := _segments.find(hit_segment)
		if idx >= 0:
			_flash_segment(idx, 0.1)

	if _phase == 1 and current_hp <= max_hp * phase2_hp_threshold:
		_enter_state(State.PHASE_TRANSITION)
	elif current_hp <= 0.0:
		_enter_state(State.DEFEATED)


func _physics_process(delta: float) -> void:
	if _target_player == null or not is_instance_valid(_target_player):
		_find_player()

	_update_flash_timers(delta)

	if _state == State.DEFEATED:
		_process_defeated(delta)
		return

	_state_timer += delta
	_pulse_core_material()

	match _state:
		State.UNDERGROUND_APPROACH:
			_process_underground_approach(delta)
		State.AERIAL_ARC:
			_process_aerial_arc(delta)
		State.COIL_SWEEP:
			_process_coil_sweep(delta)
		State.SKY_LASER:
			_process_sky_laser(delta)
		State.ENCIRCLE_TRAP:
			_process_encircle_trap(delta)
		State.MULTI_BREACH_SLAM:
			_process_multi_breach_slam(delta)
		State.METEOR_BARRAGE:
			_process_meteor_barrage(delta)
		State.PHASE_TRANSITION:
			_process_phase_transition(delta)

	_update_segment_transforms()


func _current_speed(speed: float) -> float:
	return speed * (phase2_speed_multiplier if _phase >= 2 else 1.0)


func _current_segment_spacing() -> float:
	return segment_spacing * _size_scale


func _process_underground_approach(delta: float) -> void:
	var target := Vector3(_breach_point.x, -13.0, _breach_point.z)
	_move_head_toward(target, _current_speed(base_speed), turn_speed * 1.15, delta)

	_update_ground_ring(_breach_point, 1.0, 12.0)

	var horiz_dist := Vector2(_head_pos.x - _breach_point.x, _head_pos.z - _breach_point.z).length()
	if horiz_dist < 9.0 and _state_timer >= 1.1:
		_enter_state(_pick_next_attack(true))


func _process_aerial_arc(delta: float) -> void:
	_telegraph_ring.visible = _head_pos.y < 1.5
	if _arc_phase == 0:
		_move_head_toward(_apex_point, _current_speed(charge_speed), turn_speed * 1.35, delta)
		if _head_pos.y >= _apex_point.y - 3.5 or _head_pos.distance_to(_apex_point) < 6.5:
			_arc_phase = 1
	else:
		_move_head_toward(_dive_point, _current_speed(charge_speed), turn_speed * 1.1, delta)
		if _head_pos.y <= -6.0 and _state_timer > 1.8:
			_enter_state(_pick_next_attack(false))


func _process_coil_sweep(delta: float) -> void:
	_telegraph_ring.visible = false
	_sweep_angle += _sweep_dir * 0.65 * delta
	var center := _get_player_xz()
	var radius := 27.0 * (1.15 if _phase >= 2 else 1.0)
	var desired := Vector3(
		clampf(center.x + cos(_sweep_angle) * radius, -arena_bounds, arena_bounds),
		(3.6 + 1.6 * sin(_state_timer * 2.2)) * (1.25 if _phase >= 2 else 1.0),
		clampf(center.z + sin(_sweep_angle) * radius, -arena_bounds, arena_bounds)
	)
	_move_head_toward(desired, _current_speed(base_speed * 0.95), turn_speed * 1.25, delta)

	var fire_cd := projectile_interval * (0.72 if _phase >= 2 else 1.0)
	_fire_timer += delta
	if _fire_timer >= fire_cd:
		_fire_timer = 0.0
		_fire_from_exposed_segment()

	if _state_timer >= 6.5:
		_enter_state(State.UNDERGROUND_APPROACH)


func _process_sky_laser(delta: float) -> void:
	var player_xz := _get_player_xz()
	if _sub_phase == 0:
		# Climb high into the sky above the arena
		_telegraph_ring.visible = false
		_laser_root.visible = false
		_laser_impact_ring.visible = false
		_move_head_toward(_laser_vantage, _current_speed(charge_speed * 1.05), turn_speed * 1.4, delta)
		if _head_pos.y >= _laser_vantage.y - 4.0 or _state_timer >= 2.1:
			_sub_phase = 1
			_state_timer = 0.0
			_laser_target = Vector3(player_xz.x, 0.1, player_xz.z)
	elif _sub_phase == 1:
		# Circle high overhead while aiming laser sight at player
		_sweep_angle += _sweep_dir * 0.85 * delta
		var hover_alt := 29.0 if _phase == 1 else 36.0
		var hover_pos := _clamp_to_arena(player_xz + Vector3(cos(_sweep_angle) * 20.0, hover_alt, sin(_sweep_angle) * 20.0))
		_move_head_toward(hover_pos, _current_speed(base_speed * 0.85), turn_speed * 1.4, delta)

		var aim_duration := 1.85 if _phase == 1 else 1.55
		if _state_timer < aim_duration - 0.32:
			var desired_ground := Vector3(player_xz.x, 0.1, player_xz.z)
			_laser_target = _laser_target.move_toward(desired_ground, laser_track_speed * delta)

		var origin := _get_laser_origin()
		_update_laser_meshes(origin, _laser_target, true, 0.14 * _size_scale)

		if _state_timer >= aim_duration:
			_sub_phase = 2
			_state_timer = 0.0
			_flash_segment(0, 0.3)
	else:
		# Fire thick continuous laser beam sweeping slightly toward player
		_sweep_angle += _sweep_dir * 0.7 * delta
		var hover_alt := 29.0 if _phase == 1 else 36.0
		var hover_pos := _clamp_to_arena(player_xz + Vector3(cos(_sweep_angle) * 20.0, hover_alt, sin(_sweep_angle) * 20.0))
		_move_head_toward(hover_pos, _current_speed(base_speed * 0.75), turn_speed * 1.3, delta)

		var sweep_speed := 4.5 if _phase == 1 else 6.8
		_laser_target = _laser_target.move_toward(Vector3(player_xz.x, 0.1, player_xz.z), sweep_speed * delta)

		var origin := _get_laser_origin()
		var beam_radius := 1.55 * _size_scale
		_update_laser_meshes(origin, _laser_target, false, beam_radius)
		_check_laser_hit(origin, _laser_target, beam_radius)

		var fire_duration := 1.25 if _phase == 1 else 1.55
		if _state_timer >= fire_duration:
			_hide_telegraphs()
			_enter_state(State.UNDERGROUND_APPROACH)


func _process_encircle_trap(delta: float) -> void:
	_telegraph_ring.visible = false
	var center := _get_player_xz()
	var min_radius := 14.0 if _phase == 1 else 18.0
	_encircle_radius = maxf(min_radius, _encircle_radius - 3.6 * delta)
	_sweep_angle += _sweep_dir * 1.45 * delta

	var ring_height := (2.4 + 0.8 * sin(_state_timer * 3.0)) * _size_scale
	var desired := Vector3(
		clampf(center.x + cos(_sweep_angle) * _encircle_radius, -arena_bounds, arena_bounds),
		ring_height,
		clampf(center.z + sin(_sweep_angle) * _encircle_radius, -arena_bounds, arena_bounds)
	)
	_move_head_toward(desired, _current_speed(charge_speed * 0.95), turn_speed * 1.75, delta)

	# Periodic inward volley from multiple surrounding segments
	_fire_timer += delta
	var volley_interval := 1.35 if _phase == 1 else 1.05
	if _fire_timer >= volley_interval:
		_fire_timer = 0.0
		_fire_ring_volley(5 if _phase == 1 else 7)

	if _state_timer >= 5.2:
		_enter_state(State.UNDERGROUND_APPROACH)


func _process_multi_breach_slam(delta: float) -> void:
	var player_xz := _get_player_xz()
	if _sub_phase == 0:
		# Underground telegraph before rapid lunge
		var target := Vector3(_breach_point.x, -11.0, _breach_point.z)
		_move_head_toward(target, _current_speed(charge_speed), turn_speed * 1.5, delta)
		_update_ground_ring(_breach_point, 0.95, 16.0)

		var horiz_dist := Vector2(_head_pos.x - _breach_point.x, _head_pos.z - _breach_point.z).length()
		if horiz_dist < 8.5 and _state_timer >= 0.72:
			_sub_phase = 1
			_state_timer = 0.0
			var to_player := player_xz - _breach_point
			var dir := Vector3(to_player.x, 0.0, to_player.z).normalized()
			if dir.length_squared() < 0.01:
				dir = _head_forward
				dir.y = 0.0
				dir = dir.normalized()
			_apex_point = _clamp_to_arena(_breach_point + dir * 18.0)
			_apex_point.y = 7.5 if _phase == 1 else 10.5
			_dive_point = _clamp_to_arena(_breach_point + dir * 40.0)
			_dive_point.y = -13.0
	elif _sub_phase == 1:
		_telegraph_ring.visible = _head_pos.y < 1.5
		_move_head_toward(_apex_point, _current_speed(charge_speed * 1.15), turn_speed * 1.6, delta)
		if _head_pos.y >= _apex_point.y - 2.2 or _head_pos.distance_to(_apex_point) < 6.0:
			_sub_phase = 2
	else:
		_telegraph_ring.visible = false
		_move_head_toward(_dive_point, _current_speed(charge_speed * 1.15), turn_speed * 1.35, delta)
		if _head_pos.y <= -7.5 and _state_timer > 1.25:
			_slam_remaining -= 1
			if _slam_remaining > 0:
				_sub_phase = 0
				_state_timer = 0.0
				var offset := Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0))
				_breach_point = _clamp_to_arena(player_xz + offset)
			else:
				_enter_state(State.UNDERGROUND_APPROACH)


func _process_meteor_barrage(delta: float) -> void:
	_telegraph_ring.visible = false
	var player_xz := _get_player_xz()
	if _sub_phase == 0:
		# Rise to high arc pass over the player
		_move_head_toward(_apex_point, _current_speed(charge_speed), turn_speed * 1.35, delta)
		_fire_timer += delta
		if _head_pos.y > 10.0 and _fire_timer >= 0.75:
			_fire_timer = 0.0
			_fire_barrage_rain(4 if _phase == 1 else 6, player_xz)
		if _head_pos.distance_to(_apex_point) < 8.0 or _state_timer >= 2.6:
			_sub_phase = 1
	else:
		_move_head_toward(_dive_point, _current_speed(charge_speed), turn_speed * 1.2, delta)
		_fire_timer += delta
		if _head_pos.y > 8.0 and _fire_timer >= 0.75:
			_fire_timer = 0.0
			_fire_barrage_rain(4 if _phase == 1 else 6, player_xz)
		if _head_pos.y <= -8.0 and _state_timer > 2.0:
			_enter_state(State.UNDERGROUND_APPROACH)


func _process_phase_transition(delta: float) -> void:
	_hide_telegraphs()
	var t := clampf(_state_timer / maxf(0.01, phase2_transition_duration), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)

	current_hp = lerpf(_transition_start_hp, max_hp, eased)
	health_changed.emit(current_hp, max_hp)

	_size_scale = lerpf(1.0, phase2_scale_multiplier, eased)
	for seg in _segments:
		seg.scale = Vector3.ONE * _size_scale

	var surge_target := _clamp_to_arena(_head_pos + _head_forward * 24.0)
	surge_target.y = maxf(10.0, _head_pos.y + 8.0)
	_move_head_toward(surge_target, base_speed * 0.85, turn_speed * 0.9, delta)

	if t >= 1.0:
		current_hp = max_hp
		_size_scale = phase2_scale_multiplier
		for seg in _segments:
			seg.scale = Vector3.ONE * _size_scale
		health_changed.emit(current_hp, max_hp)
		_enter_state(State.SKY_LASER)


func _process_defeated(delta: float) -> void:
	_hide_telegraphs()
	_state_timer += delta
	var shrink_step := int(_state_timer * 24.0)
	for i in range(_segments.size()):
		if i <= shrink_step and _segments[i].visible:
			_segments[i].scale = _segments[i].scale.move_toward(Vector3.ZERO, delta * 5.0)
			if _segments[i].scale.x <= 0.08:
				_segments[i].visible = false


func _enter_state(new_state: State) -> void:
	_state = new_state
	_state_timer = 0.0
	_fire_timer = 0.0
	_sub_phase = 0
	if new_state != State.SKY_LASER:
		_laser_root.visible = false
		_laser_impact_ring.visible = false

	var player_pos := _get_player_xz()
	match new_state:
		State.UNDERGROUND_APPROACH:
			state_changed.emit("Aproximação Subterrânea")
			var offset := Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
			_breach_point = _clamp_to_arena(player_pos + offset)
		State.AERIAL_ARC:
			_last_attack = State.AERIAL_ARC
			state_changed.emit("Salto Orbital")
			_arc_phase = 0
			var horiz_dir := _flat_direction_to(player_pos)
			_apex_point = _clamp_to_arena(_breach_point + horiz_dir * 22.0)
			_apex_point.y = randf_range(22.0, 30.0)
			_dive_point = _clamp_to_arena(_breach_point + horiz_dir * 52.0)
			_dive_point.y = -16.0
		State.COIL_SWEEP:
			_last_attack = State.COIL_SWEEP
			state_changed.emit("Varredura e Disparo")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_sweep_angle = atan2(_head_pos.z - player_pos.z, _head_pos.x - player_pos.x)
		State.SKY_LASER:
			_last_attack = State.SKY_LASER
			state_changed.emit("Laser Orbital")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_sweep_angle = randf_range(0.0, TAU)
			var alt := 29.0 if _phase == 1 else 36.0
			_laser_vantage = _clamp_to_arena(player_pos + Vector3(cos(_sweep_angle) * 20.0, 0.0, sin(_sweep_angle) * 20.0))
			_laser_vantage.y = alt
			_laser_target = Vector3(player_pos.x, 0.1, player_pos.z)
		State.ENCIRCLE_TRAP:
			_last_attack = State.ENCIRCLE_TRAP
			state_changed.emit("Cerco Metálico")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_encircle_radius = 28.0 if _phase == 1 else 34.0
			_sweep_angle = atan2(_head_pos.z - player_pos.z, _head_pos.x - player_pos.x)
		State.MULTI_BREACH_SLAM:
			_last_attack = State.MULTI_BREACH_SLAM
			state_changed.emit("Bote Múltiplo")
			_slam_remaining = 2 if _phase == 1 else 3
			_breach_point = _clamp_to_arena(player_pos + Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0)))
		State.METEOR_BARRAGE:
			_last_attack = State.METEOR_BARRAGE
			state_changed.emit("Bombardeio Aéreo")
			var horiz_dir := _flat_direction_to(player_pos)
			_apex_point = _clamp_to_arena(player_pos + horiz_dir * 12.0)
			_apex_point.y = 24.0 if _phase == 1 else 30.0
			_dive_point = _clamp_to_arena(player_pos + horiz_dir * 48.0)
			_dive_point.y = -14.0
		State.PHASE_TRANSITION:
			_phase = 2
			_transition_start_hp = current_hp
			_apply_phase_visuals(2)
			phase_changed.emit(2)
			state_changed.emit("FASE 2: FORMA COLOSSAL!")
		State.DEFEATED:
			state_changed.emit("Destruído")
			defeated.emit()


func _pick_next_attack(from_underground: bool) -> State:
	var pool: Array[State]
	if from_underground:
		pool = [State.AERIAL_ARC, State.SKY_LASER, State.ENCIRCLE_TRAP, State.MULTI_BREACH_SLAM, State.METEOR_BARRAGE]
	else:
		pool = [State.COIL_SWEEP, State.SKY_LASER, State.ENCIRCLE_TRAP, State.UNDERGROUND_APPROACH]

	pool.erase(_last_attack)
	return pool[randi() % pool.size()]


func _flat_direction_to(target_xz: Vector3) -> Vector3:
	var to_target := target_xz - Vector3(_head_pos.x, 0.0, _head_pos.z)
	var dir := Vector3(to_target.x, 0.0, to_target.z).normalized()
	return dir if dir.length_squared() >= 0.01 else Vector3.FORWARD


func _update_ground_ring(center: Vector3, base_scale: float, pulse_rate: float) -> void:
	_telegraph_ring.visible = true
	_telegraph_ring.global_position = Vector3(center.x, 0.06, center.z)
	var pulse := _size_scale * base_scale * (1.0 + 0.18 * sin(_state_timer * pulse_rate))
	_telegraph_ring.scale = Vector3(pulse, 1.0, pulse)


func _get_laser_origin() -> Vector3:
	return _head_pos + _head_forward * (2.6 * _size_scale)


func _update_laser_meshes(origin: Vector3, target: Vector3, aim_only: bool, beam_radius: float) -> void:
	var delta := target - origin
	var dist := maxf(0.1, delta.length())

	_laser_root.visible = true
	_laser_root.global_position = origin
	_safe_look_at(_laser_root, target)

	_laser_aim_mesh.visible = aim_only
	_laser_outer_mesh.visible = not aim_only
	_laser_core_mesh.visible = not aim_only

	if aim_only:
		_laser_aim_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		_laser_aim_mesh.scale = Vector3(beam_radius, dist, beam_radius)
		var blink := 0.45 + 0.55 * absf(sin(_state_timer * 18.0))
		_laser_aim_mat.albedo_color.a = blink
	else:
		_laser_outer_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		_laser_outer_mesh.scale = Vector3(beam_radius, dist, beam_radius)
		_laser_core_mesh.position = Vector3(0.0, 0.0, -dist * 0.5)
		_laser_core_mesh.scale = Vector3(beam_radius * 0.45, dist, beam_radius * 0.45)

	_laser_impact_ring.visible = true
	_laser_impact_ring.global_position = Vector3(target.x, 0.08, target.z)
	var impact_scale := (0.55 if aim_only else 1.25) * _size_scale
	_laser_impact_ring.scale = Vector3(impact_scale, 1.0, impact_scale)


func _check_laser_hit(origin: Vector3, target: Vector3, beam_radius: float) -> void:
	if _target_player == null or not is_instance_valid(_target_player):
		return
	var player_center := _target_player.global_position + Vector3(0.0, 0.9, 0.0)
	var closest := Geometry3D.get_closest_point_to_segment(player_center, origin, target)
	if player_center.distance_to(closest) <= beam_radius * 0.95 and _target_player.has_method("take_damage"):
		_target_player.take_damage(laser_damage, closest)


func _hide_telegraphs() -> void:
	if _telegraph_ring != null:
		_telegraph_ring.visible = false
	if _laser_root != null:
		_laser_root.visible = false
	if _laser_impact_ring != null:
		_laser_impact_ring.visible = false


func _move_head_toward(target: Vector3, speed: float, turn_rate: float, delta: float) -> void:
	var to_target := target - _head_pos
	if to_target.length_squared() > 0.001:
		var desired_dir := to_target.normalized()
		_head_forward = _steer_direction(_head_forward, desired_dir, turn_rate * delta)

	_head_pos += _head_forward * speed * delta
	if _path_points.is_empty() or _head_pos.distance_to(_path_points[_path_points.size() - 1]) >= 0.35:
		_path_points.append(_head_pos)
		var max_points := int((segment_count * segment_spacing * phase2_scale_multiplier) / 0.35) + 60
		if _path_points.size() > max_points:
			_path_points.remove_at(0)


func _steer_direction(current: Vector3, target: Vector3, max_angle: float) -> Vector3:
	var angle := current.angle_to(target)
	if angle <= 0.0001:
		return target
	var axis := current.cross(target)
	if axis.length_squared() < 0.0001:
		axis = Vector3.UP if absf(current.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	else:
		axis = axis.normalized()
	return current.rotated(axis, minf(angle, max_angle)).normalized()


func _update_segment_transforms() -> void:
	if _segments.is_empty() or _path_points.is_empty():
		return

	var head := _segments[0]
	head.global_position = _head_pos
	_safe_look_at(head, _head_pos + _head_forward)

	var path_idx := _path_points.size() - 1
	var prev_sample := _head_pos
	var accumulated := 0.0
	var seg_idx := 1

	var spacing := _current_segment_spacing()
	while seg_idx < _segments.size() and path_idx >= 0:
		var target_dist := seg_idx * spacing
		var pt := _path_points[path_idx]
		var step_dist := prev_sample.distance_to(pt)

		if accumulated + step_dist >= target_dist and step_dist > 0.0001:
			var t := (target_dist - accumulated) / step_dist
			var pos := prev_sample.lerp(pt, t)
			var seg := _segments[seg_idx]
			seg.global_position = pos
			_safe_look_at(seg, _segments[seg_idx - 1].global_position)
			seg_idx += 1
		else:
			accumulated += step_dist
			prev_sample = pt
			path_idx -= 1

	# Fallback for any remaining segments if path history is shorter than total length
	while seg_idx < _segments.size():
		var prev_seg := _segments[seg_idx - 1]
		var seg := _segments[seg_idx]
		var back_dir := prev_seg.global_transform.basis.z
		seg.global_position = prev_seg.global_position + back_dir * spacing
		_safe_look_at(seg, prev_seg.global_position)
		seg_idx += 1


func _safe_look_at(node: Node3D, target_pos: Vector3) -> void:
	var to_target := target_pos - node.global_position
	if to_target.length_squared() < 0.0001:
		return
	var dir := to_target.normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	node.look_at(target_pos, up)


func _fire_from_exposed_segment() -> void:
	if _target_player == null:
		return
	var candidates: Array[int] = []
	for i in range(1, _segments.size() - 1):
		if _segments[i].global_position.y > 1.2:
			candidates.append(i)
	if candidates.is_empty():
		return

	var chosen_idx: int = candidates[randi() % candidates.size()]
	_spawn_projectile_from_segment(chosen_idx, _target_player.global_position + Vector3(0.0, 1.0, 0.0), projectile_speed)


func _fire_ring_volley(count: int) -> void:
	if _target_player == null:
		return
	var exposed: Array[int] = []
	for i in range(2, _segments.size() - 1, 5):
		if _segments[i].global_position.y > 0.8:
			exposed.append(i)
	if exposed.is_empty():
		return

	exposed.shuffle()
	var shots := mini(count, exposed.size())
	var aim_base := _target_player.global_position + Vector3(0.0, 1.0, 0.0)
	for n in range(shots):
		var spread := Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
		_spawn_projectile_from_segment(exposed[n], aim_base + spread, projectile_speed * 0.85)


func _fire_barrage_rain(count: int, player_xz: Vector3) -> void:
	var high_segments: Array[int] = []
	for i in range(1, _segments.size() - 1, 4):
		if _segments[i].global_position.y > 9.0:
			high_segments.append(i)
	if high_segments.is_empty():
		return

	high_segments.shuffle()
	var shots := mini(count, high_segments.size())
	for n in range(shots):
		var target := Vector3(
			player_xz.x + randf_range(-14.0, 14.0),
			0.2,
			player_xz.z + randf_range(-14.0, 14.0)
		)
		_spawn_projectile_from_segment(high_segments[n], _clamp_to_arena(target), projectile_speed * 0.95)


func _spawn_projectile_from_segment(seg_idx: int, aim_pos: Vector3, speed: float) -> void:
	var seg := _segments[seg_idx]
	_flash_segment(seg_idx, 0.22)
	var proj := SerpentProjectile.new()
	get_parent().add_child(proj)
	var dmg := projectile_damage * (1.25 if _phase >= 2 else 1.0)
	proj.setup(seg.global_position, aim_pos, speed, dmg)


func _flash_segment(idx: int, duration: float) -> void:
	if idx < 0 or idx >= _segment_cores.size():
		return
	_flash_timers[idx] = duration
	for core_mesh in _segment_cores[idx]:
		(core_mesh as MeshInstance3D).material_override = _hit_flash_mat


func _update_flash_timers(delta: float) -> void:
	if _flash_timers.is_empty():
		return
	var finished: Array[int] = []
	for idx in _flash_timers.keys():
		_flash_timers[idx] -= delta
		if _flash_timers[idx] <= 0.0:
			finished.append(idx)
	for idx in finished:
		_flash_timers.erase(idx)
		for core_mesh in _segment_cores[idx]:
			(core_mesh as MeshInstance3D).material_override = null


func _pulse_core_material() -> void:
	var hp_ratio := current_hp / maxf(1.0, max_hp)
	var pulse_speed := (8.5 if _phase >= 2 else 4.5) if hp_ratio > 0.45 else 11.0
	var strength := (4.8 if _phase >= 2 else 3.2) if hp_ratio > 0.45 else 5.5
	if _core_mat is ShaderMaterial:
		var sm := _core_mat as ShaderMaterial
		sm.set_shader_parameter("pulse_speed", pulse_speed)
		sm.set_shader_parameter("emission_strength", strength)
	elif _core_mat is StandardMaterial3D:
		(_core_mat as StandardMaterial3D).emission_energy_multiplier = 2.8 + 1.1 * sin(Time.get_ticks_msec() * 0.001 * pulse_speed)


func _apply_phase_visuals(phase: int) -> void:
	if _core_mat is ShaderMaterial:
		var sm := _core_mat as ShaderMaterial
		if phase >= 2:
			sm.set_shader_parameter("core_color", Color(1.0, 0.12, 0.48, 1.0))
			sm.set_shader_parameter("rim_color", Color(1.0, 0.85, 0.35, 1.0))
		else:
			sm.set_shader_parameter("core_color", Color(1.0, 0.22, 0.12, 1.0))
			sm.set_shader_parameter("rim_color", Color(1.0, 0.72, 0.25, 1.0))
	elif _core_mat is StandardMaterial3D:
		var std := _core_mat as StandardMaterial3D
		std.emission = Color(1.0, 0.12, 0.48) if phase >= 2 else Color(1.0, 0.15, 0.08)


func _reset_serpent_pose() -> void:
	_head_pos = Vector3(0.0, -14.0, -48.0)
	_head_forward = Vector3.FORWARD
	_path_points.clear()
	var total_points := int((segment_count * segment_spacing * phase2_scale_multiplier) / 0.35) + 20
	for i in range(total_points, -1, -1):
		_path_points.append(_head_pos - _head_forward * (i * 0.35))
	_update_segment_transforms()


func _find_player() -> void:
	_target_player = get_tree().get_first_node_in_group("player") as Node3D


func _get_player_xz() -> Vector3:
	if _target_player != null and is_instance_valid(_target_player):
		return Vector3(_target_player.global_position.x, 0.0, _target_player.global_position.z)
	return Vector3.ZERO


func _clamp_to_arena(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, -arena_bounds, arena_bounds),
		pos.y,
		clampf(pos.z, -arena_bounds, arena_bounds)
	)


func _init_materials() -> void:
	_armor_dark_mat = StandardMaterial3D.new()
	_armor_dark_mat.albedo_color = Color(0.13, 0.15, 0.19)
	_armor_dark_mat.metallic = 0.92
	_armor_dark_mat.roughness = 0.28

	_armor_trim_mat = StandardMaterial3D.new()
	_armor_trim_mat.albedo_color = Color(0.32, 0.36, 0.42)
	_armor_trim_mat.metallic = 0.88
	_armor_trim_mat.roughness = 0.34

	var core_shader := load("res://bosses/destroyer_serpent/shaders/boss_core.gdshader") as Shader
	if core_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = core_shader
		_core_mat = sm
	else:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color = Color(0.95, 0.18, 0.12)
		fallback.emission_enabled = true
		fallback.emission = Color(1.0, 0.15, 0.08)
		fallback.emission_energy_multiplier = 3.2
		fallback.roughness = 0.2
		_core_mat = fallback

	_hit_flash_mat = StandardMaterial3D.new()
	_hit_flash_mat.albedo_color = Color(1.0, 0.92, 0.7)
	_hit_flash_mat.emission_enabled = true
	_hit_flash_mat.emission = Color(1.0, 0.85, 0.5)
	_hit_flash_mat.emission_energy_multiplier = 6.0

	_telegraph_mat = StandardMaterial3D.new()
	_telegraph_mat.albedo_color = Color(1.0, 0.15, 0.1, 0.8)
	_telegraph_mat.emission_enabled = true
	_telegraph_mat.emission = Color(1.0, 0.18, 0.1)
	_telegraph_mat.emission_energy_multiplier = 2.8
	_telegraph_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_laser_aim_mat = StandardMaterial3D.new()
	_laser_aim_mat.albedo_color = Color(1.0, 0.28, 0.12, 0.75)
	_laser_aim_mat.emission_enabled = true
	_laser_aim_mat.emission = Color(1.0, 0.25, 0.1)
	_laser_aim_mat.emission_energy_multiplier = 3.5
	_laser_aim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_aim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_laser_fire_mat = StandardMaterial3D.new()
	_laser_fire_mat.albedo_color = Color(1.0, 0.18, 0.22, 0.65)
	_laser_fire_mat.emission_enabled = true
	_laser_fire_mat.emission = Color(1.0, 0.15, 0.25)
	_laser_fire_mat.emission_energy_multiplier = 4.8
	_laser_fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_laser_core_mat = StandardMaterial3D.new()
	_laser_core_mat.albedo_color = Color(1.0, 0.96, 0.92)
	_laser_core_mat.emission_enabled = true
	_laser_core_mat.emission = Color(1.0, 0.9, 0.82)
	_laser_core_mat.emission_energy_multiplier = 6.5
	_laser_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _build_telegraph_ring() -> void:
	_telegraph_ring = MeshInstance3D.new()
	_telegraph_ring.name = "TelegraphRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 3.2
	ring_mesh.outer_radius = 4.2
	ring_mesh.rings = 24
	ring_mesh.ring_segments = 8
	_telegraph_ring.mesh = ring_mesh
	_telegraph_ring.material_override = _telegraph_mat
	_telegraph_ring.visible = false
	add_child(_telegraph_ring)


func _build_laser_visuals() -> void:
	_laser_root = Node3D.new()
	_laser_root.name = "LaserBeam"
	_laser_root.visible = false
	add_child(_laser_root)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 14

	_laser_aim_mesh = _add_mesh(_laser_root, cyl, Vector3.ZERO, _laser_aim_mat)
	_laser_aim_mesh.rotation.x = PI * 0.5

	_laser_outer_mesh = _add_mesh(_laser_root, cyl, Vector3.ZERO, _laser_fire_mat)
	_laser_outer_mesh.rotation.x = PI * 0.5

	_laser_core_mesh = _add_mesh(_laser_root, cyl, Vector3.ZERO, _laser_core_mat)
	_laser_core_mesh.rotation.x = PI * 0.5

	_laser_impact_ring = MeshInstance3D.new()
	_laser_impact_ring.name = "LaserImpactRing"
	var impact_mesh := TorusMesh.new()
	impact_mesh.inner_radius = 1.2
	impact_mesh.outer_radius = 1.9
	impact_mesh.rings = 24
	impact_mesh.ring_segments = 8
	_laser_impact_ring.mesh = impact_mesh
	_laser_impact_ring.material_override = _telegraph_mat
	_laser_impact_ring.visible = false
	add_child(_laser_impact_ring)


func _build_serpent() -> void:
	_segments_root = Node3D.new()
	_segments_root.name = "Segments"
	add_child(_segments_root)

	_segments.clear()
	_segment_cores.clear()

	for i in range(segment_count):
		var seg: Node3D
		var cores: Array = []
		if i == 0:
			seg = _create_head_segment(cores)
		elif i == segment_count - 1:
			seg = _create_tail_segment(cores)
		else:
			seg = _create_body_segment(i, cores)
		_attach_hurtbox(seg, body_radius * (1.35 if i == 0 else 1.15))
		_segments_root.add_child(seg)
		_segments.append(seg)
		_segment_cores.append(cores)


func _create_head_segment(cores: Array) -> Node3D:
	var head := Node3D.new()
	head.name = "Head"

	# Main armored skull (-Z is forward)
	_add_box(head, Vector3(2.9, 2.1, 3.4), Vector3.ZERO, _armor_dark_mat)
	# Upper ridge armor
	_add_box(head, Vector3(1.9, 0.75, 2.8), Vector3(0.0, 1.25, 0.15), _armor_trim_mat)
	# Front tapered snout
	var snout := _add_mesh(head, PrismMesh.new(), Vector3(0.0, -0.1, -2.4), _armor_trim_mat)
	(snout.mesh as PrismMesh).size = Vector3(2.3, 1.6, 1.8)
	snout.rotation = Vector3(-PI * 0.5, 0.0, 0.0)

	# Mechanical mandibles
	for side in [-1.0, 1.0]:
		var jaw := _add_box(head, Vector3(0.52, 0.65, 2.6), Vector3(side * 1.35, -0.25, -2.5), _armor_trim_mat)
		jaw.rotation.y = side * -0.28

		# Glowing red optic sensors
		var eye := _add_sphere(head, 0.4, Vector3(side * 1.22, 0.48, -1.3), _core_mat)
		cores.append(eye)

	var head_light := OmniLight3D.new()
	head_light.light_color = Color(1.0, 0.2, 0.12)
	head_light.light_energy = 2.2
	head_light.omni_range = 12.0
	head_light.position = Vector3(0.0, 0.5, -1.8)
	head.add_child(head_light)

	return head


func _create_body_segment(index: int, cores: Array) -> Node3D:
	var seg := Node3D.new()
	seg.name = "Segment_%02d" % index

	var cyl := CylinderMesh.new()
	cyl.top_radius = body_radius
	cyl.bottom_radius = body_radius
	cyl.height = 1.45
	cyl.radial_segments = 12
	var body_mesh := _add_mesh(seg, cyl, Vector3.ZERO, _armor_dark_mat)
	body_mesh.rotation.x = PI * 0.5

	var ring := TorusMesh.new()
	ring.inner_radius = body_radius * 0.88
	ring.outer_radius = body_radius * 1.24
	ring.rings = 16
	ring.ring_segments = 6
	var ring_mesh := _add_mesh(seg, ring, Vector3.ZERO, _armor_trim_mat)
	ring_mesh.rotation.x = PI * 0.5

	# Dorsal spine plate
	_add_box(seg, Vector3(0.32, 0.65, 1.0), Vector3(0.0, body_radius + 0.25, 0.0), _armor_trim_mat)

	# Side glowing Destroyer cores
	for side in [-1.0, 1.0]:
		var core := _add_sphere(seg, 0.34, Vector3(side * (body_radius + 0.14), 0.0, 0.0), _core_mat)
		cores.append(core)

	return seg


func _create_tail_segment(cores: Array) -> Node3D:
	var tail := Node3D.new()
	tail.name = "Tail"

	var cone := CylinderMesh.new()
	cone.top_radius = body_radius * 0.9
	cone.bottom_radius = 0.12
	cone.height = 2.8
	cone.radial_segments = 12
	var cone_mesh := _add_mesh(tail, cone, Vector3(0.0, 0.0, 0.6), _armor_dark_mat)
	cone_mesh.rotation.x = PI * 0.5

	var tip := _add_sphere(tail, 0.28, Vector3(0.0, 0.0, 2.05), _core_mat)
	cores.append(tip)

	return tail


func _attach_hurtbox(seg: Node3D, radius: float) -> void:
	var area := Area3D.new()
	area.name = "Hurtbox"
	area.add_to_group("boss_hurtbox")
	area.set_meta("boss_ref", self)
	area.set_meta("segment_node", seg)

	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	col.shape = shape
	area.add_child(col)

	area.body_entered.connect(_on_segment_body_entered)
	seg.add_child(area)


func _on_segment_body_entered(body: Node3D) -> void:
	if _state == State.DEFEATED:
		return
	if body.is_in_group("player") and body.has_method("take_damage"):
		body.take_damage(contact_damage, body.global_position)


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _add_box(parent: Node3D, box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = box_size
	return _add_mesh(parent, box, pos, mat)


func _add_sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 10
	sphere.rings = 6
	return _add_mesh(parent, sphere, pos, mat)
