extends Node
## Ataques/estados do Destroyer: máquina de estados, padrões de ataque,
## laser, projéteis, transição de fase e animação de derrota.
## Valores de balanceamento continuam exportados na raiz (fachada).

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

var state: State = State.UNDERGROUND_APPROACH
var state_timer: float = 0.0

var _boss: Node3D
var _body: Node3D
var _movement: Node
var _last_attack: State = State.AERIAL_ARC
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
var _transition_start_hp: float = 0.0


func setup(boss: Node3D, body: Node3D, movement: Node) -> void:
	_boss = boss
	_body = body
	_movement = movement


func tick(delta: float) -> void:
	if state == State.DEFEATED:
		process_defeated(delta)
		return
	state_timer += delta
	_body.pulse_core_material()
	match state:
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
			process_phase_transition(delta)
	_movement.update_segment_transforms()


func is_defeated() -> bool:
	return state == State.DEFEATED


func is_in_phase_transition() -> bool:
	return state == State.PHASE_TRANSITION


func _current_speed(speed: float) -> float:
	return speed * (_boss.phase2_speed_multiplier if _boss.phase >= 2 else 1.0)


func _process_underground_approach(delta: float) -> void:
	var target := Vector3(_breach_point.x, -13.0, _breach_point.z)
	_movement.move_head_toward(target, _current_speed(_boss.base_speed), _boss.turn_speed * 1.15, delta)

	_body.update_ground_ring(_breach_point, 1.0, 12.0, state_timer)

	var horiz_dist := Vector2(_movement.head_pos.x - _breach_point.x, _movement.head_pos.z - _breach_point.z).length()
	if horiz_dist < 9.0 and state_timer >= 1.1:
		enter_state(_pick_next_attack(true))


func _process_aerial_arc(delta: float) -> void:
	_body.telegraph_ring.visible = _movement.head_pos.y < 1.5
	if _arc_phase == 0:
		_movement.move_head_toward(_apex_point, _current_speed(_boss.charge_speed), _boss.turn_speed * 1.35, delta)
		if _movement.head_pos.y >= _apex_point.y - 3.5 or _movement.head_pos.distance_to(_apex_point) < 6.5:
			_arc_phase = 1
	else:
		_movement.move_head_toward(_dive_point, _current_speed(_boss.charge_speed), _boss.turn_speed * 1.1, delta)
		if _movement.head_pos.y <= -6.0 and state_timer > 1.8:
			enter_state(_pick_next_attack(false))


func _process_coil_sweep(delta: float) -> void:
	_body.telegraph_ring.visible = false
	_sweep_angle += _sweep_dir * 0.65 * delta
	var center: Vector3 = _boss.get_player_xz()
	var radius := 27.0 * (1.15 if _boss.phase >= 2 else 1.0)
	var desired := Vector3(
		clampf(center.x + cos(_sweep_angle) * radius, -_boss.arena_bounds, _boss.arena_bounds),
		(3.6 + 1.6 * sin(state_timer * 2.2)) * (1.25 if _boss.phase >= 2 else 1.0),
		clampf(center.z + sin(_sweep_angle) * radius, -_boss.arena_bounds, _boss.arena_bounds)
	)
	_movement.move_head_toward(desired, _current_speed(_boss.base_speed * 0.95), _boss.turn_speed * 1.25, delta)

	var fire_cd: float = _boss.projectile_interval * (0.72 if _boss.phase >= 2 else 1.0)
	_fire_timer += delta
	if _fire_timer >= fire_cd:
		_fire_timer = 0.0
		_fire_from_exposed_segment()

	if state_timer >= 6.5:
		enter_state(State.UNDERGROUND_APPROACH)


func _process_sky_laser(delta: float) -> void:
	var player_xz: Vector3 = _boss.get_player_xz()
	if _sub_phase == 0:
		# Climb high into the sky above the arena
		_body.telegraph_ring.visible = false
		_body.laser_root.visible = false
		_body.laser_impact_ring.visible = false
		_movement.move_head_toward(_laser_vantage, _current_speed(_boss.charge_speed * 1.05), _boss.turn_speed * 1.4, delta)
		if _movement.head_pos.y >= _laser_vantage.y - 4.0 or state_timer >= 2.1:
			_sub_phase = 1
			state_timer = 0.0
			_laser_target = Vector3(player_xz.x, 0.1, player_xz.z)
	elif _sub_phase == 1:
		# Circle high overhead while aiming laser sight at player
		_sweep_angle += _sweep_dir * 0.85 * delta
		var hover_alt := 29.0 if _boss.phase == 1 else 36.0
		var hover_pos: Vector3 = _movement.clamp_to_arena(player_xz + Vector3(cos(_sweep_angle) * 20.0, hover_alt, sin(_sweep_angle) * 20.0))
		_movement.move_head_toward(hover_pos, _current_speed(_boss.base_speed * 0.85), _boss.turn_speed * 1.4, delta)

		var aim_duration := 1.85 if _boss.phase == 1 else 1.55
		if state_timer < aim_duration - 0.32:
			var desired_ground := Vector3(player_xz.x, 0.1, player_xz.z)
			_laser_target = _laser_target.move_toward(desired_ground, _boss.laser_track_speed * delta)

		var origin := _get_laser_origin()
		_body.update_laser_meshes(origin, _laser_target, true, 0.14 * _boss.size_scale, state_timer)

		if state_timer >= aim_duration:
			_sub_phase = 2
			state_timer = 0.0
			_body.flash_segment(0, 0.3, "fire")
	else:
		# Fire thick continuous laser beam sweeping slightly toward player
		_sweep_angle += _sweep_dir * 0.7 * delta
		var hover_alt := 29.0 if _boss.phase == 1 else 36.0
		var hover_pos: Vector3 = _movement.clamp_to_arena(player_xz + Vector3(cos(_sweep_angle) * 20.0, hover_alt, sin(_sweep_angle) * 20.0))
		_movement.move_head_toward(hover_pos, _current_speed(_boss.base_speed * 0.75), _boss.turn_speed * 1.3, delta)

		var sweep_speed := 4.5 if _boss.phase == 1 else 6.8
		_laser_target = _laser_target.move_toward(Vector3(player_xz.x, 0.1, player_xz.z), sweep_speed * delta)

		var origin := _get_laser_origin()
		var beam_radius: float = 1.55 * _boss.size_scale
		_body.update_laser_meshes(origin, _laser_target, false, beam_radius, state_timer)
		_check_laser_hit(origin, _laser_target, beam_radius)

		var fire_duration := 1.25 if _boss.phase == 1 else 1.55
		if state_timer >= fire_duration:
			_body.hide_telegraphs()
			enter_state(State.UNDERGROUND_APPROACH)


func _process_encircle_trap(delta: float) -> void:
	_body.telegraph_ring.visible = false
	var center: Vector3 = _boss.get_player_xz()
	var min_radius := 14.0 if _boss.phase == 1 else 18.0
	_encircle_radius = maxf(min_radius, _encircle_radius - 3.6 * delta)
	_sweep_angle += _sweep_dir * 1.45 * delta

	var ring_height: float = (2.4 + 0.8 * sin(state_timer * 3.0)) * _boss.size_scale
	var desired := Vector3(
		clampf(center.x + cos(_sweep_angle) * _encircle_radius, -_boss.arena_bounds, _boss.arena_bounds),
		ring_height,
		clampf(center.z + sin(_sweep_angle) * _encircle_radius, -_boss.arena_bounds, _boss.arena_bounds)
	)
	_movement.move_head_toward(desired, _current_speed(_boss.charge_speed * 0.95), _boss.turn_speed * 1.75, delta)

	# Periodic inward volley from multiple surrounding segments
	_fire_timer += delta
	var volley_interval := 1.35 if _boss.phase == 1 else 1.05
	if _fire_timer >= volley_interval:
		_fire_timer = 0.0
		_fire_ring_volley(5 if _boss.phase == 1 else 7)

	if state_timer >= 5.2:
		enter_state(State.UNDERGROUND_APPROACH)


func _process_multi_breach_slam(delta: float) -> void:
	var player_xz: Vector3 = _boss.get_player_xz()
	if _sub_phase == 0:
		# Underground telegraph before rapid lunge
		var target := Vector3(_breach_point.x, -11.0, _breach_point.z)
		_movement.move_head_toward(target, _current_speed(_boss.charge_speed), _boss.turn_speed * 1.5, delta)
		_body.update_ground_ring(_breach_point, 0.95, 16.0, state_timer)

		var horiz_dist := Vector2(_movement.head_pos.x - _breach_point.x, _movement.head_pos.z - _breach_point.z).length()
		if horiz_dist < 8.5 and state_timer >= 0.72:
			_sub_phase = 1
			state_timer = 0.0
			var to_player: Vector3 = player_xz - _breach_point
			var dir := Vector3(to_player.x, 0.0, to_player.z).normalized()
			if dir.length_squared() < 0.01:
				dir = _movement.head_forward
				dir.y = 0.0
				dir = dir.normalized()
			_apex_point = _movement.clamp_to_arena(_breach_point + dir * 18.0)
			_apex_point.y = 7.5 if _boss.phase == 1 else 10.5
			_dive_point = _movement.clamp_to_arena(_breach_point + dir * 40.0)
			_dive_point.y = -13.0
	elif _sub_phase == 1:
		_body.telegraph_ring.visible = _movement.head_pos.y < 1.5
		_movement.move_head_toward(_apex_point, _current_speed(_boss.charge_speed * 1.15), _boss.turn_speed * 1.6, delta)
		if _movement.head_pos.y >= _apex_point.y - 2.2 or _movement.head_pos.distance_to(_apex_point) < 6.0:
			_sub_phase = 2
	else:
		_body.telegraph_ring.visible = false
		_movement.move_head_toward(_dive_point, _current_speed(_boss.charge_speed * 1.15), _boss.turn_speed * 1.35, delta)
		if _movement.head_pos.y <= -7.5 and state_timer > 1.25:
			_slam_remaining -= 1
			if _slam_remaining > 0:
				_sub_phase = 0
				state_timer = 0.0
				var offset := Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0))
				_breach_point = _movement.clamp_to_arena(player_xz + offset)
			else:
				enter_state(State.UNDERGROUND_APPROACH)


func _process_meteor_barrage(delta: float) -> void:
	_body.telegraph_ring.visible = false
	var player_xz: Vector3 = _boss.get_player_xz()
	if _sub_phase == 0:
		# Rise to high arc pass over the player
		_movement.move_head_toward(_apex_point, _current_speed(_boss.charge_speed), _boss.turn_speed * 1.35, delta)
		_fire_timer += delta
		if _movement.head_pos.y > 10.0 and _fire_timer >= 0.75:
			_fire_timer = 0.0
			_fire_barrage_rain(4 if _boss.phase == 1 else 6, player_xz)
		if _movement.head_pos.distance_to(_apex_point) < 8.0 or state_timer >= 2.6:
			_sub_phase = 1
	else:
		_movement.move_head_toward(_dive_point, _current_speed(_boss.charge_speed), _boss.turn_speed * 1.2, delta)
		_fire_timer += delta
		if _movement.head_pos.y > 8.0 and _fire_timer >= 0.75:
			_fire_timer = 0.0
			_fire_barrage_rain(4 if _boss.phase == 1 else 6, player_xz)
		if _movement.head_pos.y <= -8.0 and state_timer > 2.0:
			enter_state(State.UNDERGROUND_APPROACH)


func process_phase_transition(delta: float) -> void:
	_body.hide_telegraphs()
	var t := clampf(state_timer / maxf(0.01, _boss.phase2_transition_duration), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)

	_boss.current_hp = lerpf(_transition_start_hp, _boss.max_hp, eased)
	_boss.notify_health_changed()

	_boss.size_scale = lerpf(1.0, _boss.phase2_scale_multiplier, eased)
	_body.set_segment_scale(_boss.size_scale)

	var surge_target: Vector3 = _movement.clamp_to_arena(_movement.head_pos + _movement.head_forward * 24.0)
	surge_target.y = maxf(10.0, _movement.head_pos.y + 8.0)
	_movement.move_head_toward(surge_target, _boss.base_speed * 0.85, _boss.turn_speed * 0.9, delta)

	if t >= 1.0:
		_boss.current_hp = _boss.max_hp
		_boss.size_scale = _boss.phase2_scale_multiplier
		_body.set_segment_scale(_boss.size_scale)
		_boss.notify_health_changed()
		enter_state(State.SKY_LASER)


func process_defeated(delta: float) -> void:
	_body.hide_telegraphs()
	state_timer += delta
	var shrink_step := int(state_timer * 24.0)
	for i in range(_body.segments.size()):
		if i <= shrink_step and _body.segments[i].visible:
			_body.segments[i].scale = _body.segments[i].scale.move_toward(Vector3.ZERO, delta * 5.0)
			if _body.segments[i].scale.x <= 0.08:
				_body.segments[i].visible = false


func enter_state(new_state: State) -> void:
	state = new_state
	state_timer = 0.0
	_fire_timer = 0.0
	_sub_phase = 0
	if new_state != State.SKY_LASER:
		_body.laser_root.visible = false
		_body.laser_impact_ring.visible = false

	var player_pos: Vector3 = _boss.get_player_xz()
	match new_state:
		State.UNDERGROUND_APPROACH:
			_boss.notify_state_changed("Aproximação Subterrânea")
			var offset := Vector3(randf_range(-10.0, 10.0), 0.0, randf_range(-10.0, 10.0))
			_breach_point = _movement.clamp_to_arena(player_pos + offset)
		State.AERIAL_ARC:
			_last_attack = State.AERIAL_ARC
			_boss.notify_state_changed("Salto Orbital")
			_arc_phase = 0
			var horiz_dir: Vector3 = _movement.flat_direction_to(player_pos)
			_apex_point = _movement.clamp_to_arena(_breach_point + horiz_dir * 22.0)
			_apex_point.y = randf_range(22.0, 30.0)
			_dive_point = _movement.clamp_to_arena(_breach_point + horiz_dir * 52.0)
			_dive_point.y = -16.0
		State.COIL_SWEEP:
			_last_attack = State.COIL_SWEEP
			_boss.notify_state_changed("Varredura e Disparo")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_sweep_angle = atan2(_movement.head_pos.z - player_pos.z, _movement.head_pos.x - player_pos.x)
		State.SKY_LASER:
			_last_attack = State.SKY_LASER
			_boss.notify_state_changed("Laser Orbital")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_sweep_angle = randf_range(0.0, TAU)
			var alt := 29.0 if _boss.phase == 1 else 36.0
			_laser_vantage = _movement.clamp_to_arena(player_pos + Vector3(cos(_sweep_angle) * 20.0, 0.0, sin(_sweep_angle) * 20.0))
			_laser_vantage.y = alt
			_laser_target = Vector3(player_pos.x, 0.1, player_pos.z)
		State.ENCIRCLE_TRAP:
			_last_attack = State.ENCIRCLE_TRAP
			_boss.notify_state_changed("Cerco Metálico")
			_sweep_dir = -1.0 if randf() < 0.5 else 1.0
			_encircle_radius = 28.0 if _boss.phase == 1 else 34.0
			_sweep_angle = atan2(_movement.head_pos.z - player_pos.z, _movement.head_pos.x - player_pos.x)
		State.MULTI_BREACH_SLAM:
			_last_attack = State.MULTI_BREACH_SLAM
			_boss.notify_state_changed("Bote Múltiplo")
			_slam_remaining = 2 if _boss.phase == 1 else 3
			_breach_point = _movement.clamp_to_arena(player_pos + Vector3(randf_range(-8.0, 8.0), 0.0, randf_range(-8.0, 8.0)))
		State.METEOR_BARRAGE:
			_last_attack = State.METEOR_BARRAGE
			_boss.notify_state_changed("Bombardeio Aéreo")
			var horiz_dir: Vector3 = _movement.flat_direction_to(player_pos)
			_apex_point = _movement.clamp_to_arena(player_pos + horiz_dir * 12.0)
			_apex_point.y = 24.0 if _boss.phase == 1 else 30.0
			_dive_point = _movement.clamp_to_arena(player_pos + horiz_dir * 48.0)
			_dive_point.y = -14.0
		State.PHASE_TRANSITION:
			_transition_start_hp = _boss.begin_phase_two()
			_body.apply_phase_visuals(2)
			_boss.notify_phase_changed(2)
			_boss.notify_state_changed("FASE 2: FORMA COLOSSAL!")
		State.DEFEATED:
			_boss.notify_state_changed("Destruído")
			_boss.notify_defeated()


func _pick_next_attack(from_underground: bool) -> State:
	var pool: Array[State]
	if from_underground:
		pool = [State.AERIAL_ARC, State.SKY_LASER, State.ENCIRCLE_TRAP, State.MULTI_BREACH_SLAM, State.METEOR_BARRAGE]
	else:
		pool = [State.COIL_SWEEP, State.SKY_LASER, State.ENCIRCLE_TRAP, State.UNDERGROUND_APPROACH]

	pool.erase(_last_attack)
	return pool[randi() % pool.size()]


func _get_laser_origin() -> Vector3:
	return _movement.head_pos + _movement.head_forward * (2.6 * _boss.size_scale)


func _check_laser_hit(origin: Vector3, target: Vector3, beam_radius: float) -> void:
	if _boss.target_player == null or not is_instance_valid(_boss.target_player):
		return
	var player_center: Vector3 = _boss.target_player.global_position + Vector3(0.0, 0.9, 0.0)
	var closest := Geometry3D.get_closest_point_to_segment(player_center, origin, target)
	if player_center.distance_to(closest) <= beam_radius * 0.95 and _boss.target_player.has_method("take_damage"):
		_boss.target_player.take_damage(_boss.laser_damage, closest)


func _fire_from_exposed_segment() -> void:
	if _boss.target_player == null:
		return
	var candidates: Array[int] = []
	for i in range(1, _body.segments.size() - 1):
		if _body.segments[i].global_position.y > 1.2:
			candidates.append(i)
	if candidates.is_empty():
		return

	var chosen_idx: int = candidates[randi() % candidates.size()]
	_spawn_projectile_from_segment(chosen_idx, _boss.target_player.global_position + Vector3(0.0, 1.0, 0.0), _boss.projectile_speed)


func _fire_ring_volley(count: int) -> void:
	if _boss.target_player == null:
		return
	var exposed: Array[int] = []
	for i in range(2, _body.segments.size() - 1, 5):
		if _body.segments[i].global_position.y > 0.8:
			exposed.append(i)
	if exposed.is_empty():
		return

	exposed.shuffle()
	var shots := mini(count, exposed.size())
	var aim_base: Vector3 = _boss.target_player.global_position + Vector3(0.0, 1.0, 0.0)
	for n in range(shots):
		var spread := Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
		_spawn_projectile_from_segment(exposed[n], aim_base + spread, _boss.projectile_speed * 0.85)


func _fire_barrage_rain(count: int, player_xz: Vector3) -> void:
	var high_segments: Array[int] = []
	for i in range(1, _body.segments.size() - 1, 4):
		if _body.segments[i].global_position.y > 9.0:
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
		_spawn_projectile_from_segment(high_segments[n], _movement.clamp_to_arena(target), _boss.projectile_speed * 0.95)


func _spawn_projectile_from_segment(seg_idx: int, aim_pos: Vector3, speed: float) -> void:
	var seg: Node3D = _body.segments[seg_idx]
	_body.flash_segment(seg_idx, 0.22, "fire")
	var proj := SerpentProjectile.new()
	_boss.get_parent().add_child(proj)
	var dmg: float = _boss.projectile_damage * (1.25 if _boss.phase >= 2 else 1.0)
	proj.setup(seg.global_position, aim_pos, speed, dmg)
