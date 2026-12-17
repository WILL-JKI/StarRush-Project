extends Node
## Movimento/trajetória do Destroyer: cabeça, direção, histórico de caminho
## e posicionamento dos segmentos ao longo desse histórico.

var head_pos: Vector3 = Vector3(0.0, -14.0, -48.0)
var head_forward: Vector3 = Vector3.FORWARD
var path_points: Array[Vector3] = []

var _boss: Node3D
var _body: Node3D


func setup(boss: Node3D, body: Node3D) -> void:
	_boss = boss
	_body = body


func current_segment_spacing() -> float:
	return _boss.segment_spacing * _boss.size_scale


func flat_direction_to(target_xz: Vector3) -> Vector3:
	var to_target := target_xz - Vector3(head_pos.x, 0.0, head_pos.z)
	var dir := Vector3(to_target.x, 0.0, to_target.z).normalized()
	return dir if dir.length_squared() >= 0.01 else Vector3.FORWARD


func move_head_toward(target: Vector3, speed: float, turn_rate: float, delta: float) -> void:
	var to_target := target - head_pos
	if to_target.length_squared() > 0.001:
		var desired_dir := to_target.normalized()
		head_forward = _steer_direction(head_forward, desired_dir, turn_rate * delta)

	head_pos += head_forward * speed * delta
	if path_points.is_empty() or head_pos.distance_to(path_points[path_points.size() - 1]) >= 0.35:
		path_points.append(head_pos)
		var max_points := int((_boss.segment_count * _boss.segment_spacing * _boss.phase2_scale_multiplier) / 0.35) + 60
		if path_points.size() > max_points:
			path_points.remove_at(0)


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


func update_segment_transforms() -> void:
	if _body.segments.is_empty() or path_points.is_empty():
		return

	var head: Node3D = _body.segments[0]
	head.global_position = head_pos
	_safe_look_at(head, head_pos + head_forward)

	var path_idx := path_points.size() - 1
	var prev_sample := head_pos
	var accumulated := 0.0
	var seg_idx := 1

	var spacing := current_segment_spacing()
	while seg_idx < _body.segments.size() and path_idx >= 0:
		var target_dist := seg_idx * spacing
		var pt := path_points[path_idx]
		var step_dist := prev_sample.distance_to(pt)

		if accumulated + step_dist >= target_dist and step_dist > 0.0001:
			var t := (target_dist - accumulated) / step_dist
			var pos := prev_sample.lerp(pt, t)
			var seg: Node3D = _body.segments[seg_idx]
			seg.global_position = pos
			_safe_look_at(seg, _body.segments[seg_idx - 1].global_position)
			seg_idx += 1
		else:
			accumulated += step_dist
			prev_sample = pt
			path_idx -= 1

	# Fallback for any remaining segments if path history is shorter than total length
	while seg_idx < _body.segments.size():
		var prev_seg: Node3D = _body.segments[seg_idx - 1]
		var seg: Node3D = _body.segments[seg_idx]
		var back_dir: Vector3 = prev_seg.global_transform.basis.z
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


func reset_pose() -> void:
	head_pos = Vector3(0.0, -14.0, -48.0)
	head_forward = Vector3.FORWARD
	path_points.clear()
	var total_points := int((_boss.segment_count * _boss.segment_spacing * _boss.phase2_scale_multiplier) / 0.35) + 20
	for i in range(total_points, -1, -1):
		path_points.append(head_pos - head_forward * (i * 0.35))
	update_segment_transforms()


func clamp_to_arena(pos: Vector3) -> Vector3:
	return Vector3(
		clampf(pos.x, -_boss.arena_bounds, _boss.arena_bounds),
		pos.y,
		clampf(pos.z, -_boss.arena_bounds, _boss.arena_bounds)
	)
