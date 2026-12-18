extends CharacterBody3D

signal hp_changed(current_hp: float, max_hp: float)
signal player_defeated
signal root_changed(active: bool, progress: int, required: int)

const PlayerHealth := preload("res://characters/shared/player_health.gd")
const PlayerCameraRig := preload("res://characters/shared/player_camera_rig.gd")
const PlayerWeapon := preload("res://characters/shared/player_weapon.gd")
const PlayerVisual := preload("res://characters/shared/player_visual.gd")
const LandingPreviewMarker := preload("res://characters/shared/landing_preview_marker.gd")

@export_group("Movement Feel")
@export var move_speed: float = 6.5
@export var sprint_speed: float = 11.5
## Aceleração no chão até a velocidade de andar. Separada da frenagem para
## responder rápido sem transformar a parada em patinação.
@export var acceleration: float = 46.0
## Transição andar -> correr depois de já estar em velocidade de andar.
@export var sprint_acceleration: float = 34.0
## Reversão de direção no chão: firme, mas com inércia curta e legível.
@export var reverse_acceleration: float = 44.0
## Frenagem base; o termo quadrático morde mais em alta velocidade.
@export var ground_brake: float = 40.0
@export var ground_brake_speed_factor: float = 0.62
@export var air_acceleration: float = 30.0
@export var air_reverse_acceleration: float = 34.0
## Sem input no ar o momentum é preservado por mais tempo que no chão.
@export var air_brake: float = 7.0
@export var turn_speed: float = 11.0

@export_group("Jump Feel")
## Velocidades compensadas pela gravidade maior: altura útil parecida com a
## antiga, mas subida e queda bem menos flutuantes.
@export var jump_velocity: float = 9.6
@export var double_jump_velocity: float = 9.0
@export var max_air_jumps: int = 1
@export var rising_gravity_multiplier: float = 1.65
@export var falling_gravity_multiplier: float = 2.30
@export var apex_gravity_multiplier: float = 1.25
@export var apex_velocity_threshold: float = 1.6
@export var max_fall_speed: float = 24.0
@export var coyote_time: float = 0.11
@export var jump_buffer_time: float = 0.12
## Soltar o botão cedo corta a subida (pulo curto), uma vez por ascensão.
@export var jump_cut_multiplier: float = 0.45
@export var jump_cut_min_velocity: float = 3.2

@export_group("Wall Jump")
@export var wall_jump_vertical: float = 9.9
@export var wall_jump_horizontal: float = 10.5
@export var wall_slide_max_fall: float = 3.5
@export var wall_coyote_time: float = 0.14
@export var wall_jump_lock_time: float = 0.16

@export_group("Dash")
## Média da curva continua perto dos antigos 20 m/s e a distância total é
## preservada; a saída mais baixa evita o tranco de parar/deslizar depois.
@export var dash_speed: float = 20.0
@export var dash_start_speed: float = 23.5
@export var dash_end_speed: float = 14.5
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.6

## Multiplicador temporário do hazard do terreno (item 12). A arena escreve
## 1.0 fora das zonas; dash continua livre para escapar de telegraphs.
var environment_speed_multiplier: float = 1.0
## Amuletos (etapa 37): Botas de Chumbo / Coroa de Espinhos.
var amulet_knockback_immune: bool = false
var amulet_dash_invulnerable_fraction: float = 1.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var fly_mode: bool = false
var fly_speed: float = 22.0

# Compatibility references for code that inspected the old monolithic
# controller. New code should prefer the component nodes below.
@onready var visual: Node3D = $Visual
@onready var camera_pivot: Node3D = $CameraPivot
@onready var camera_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var footstep_particles: GPUParticles3D = $FootstepParticles
@onready var dash_particles: GPUParticles3D = $DashParticles

@onready var health: PlayerHealth = $Health
@onready var camera_rig: PlayerCameraRig = $CameraRig
@onready var weapon: PlayerWeapon = $Weapon
@onready var player_visual: PlayerVisual = $PlayerVisual
@onready var animation_player: AnimationPlayer = player_visual.animation_player

var _pending_delegated: Dictionary = {}
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: Vector3 = Vector3.FORWARD
var _wall_coyote_timer: float = 0.0
var _wall_jump_lock_timer: float = 0.0
var _last_wall_normal: Vector3 = Vector3.ZERO
var _is_sprinting: bool = false
var _air_jumps_left: int = 1
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _jump_cut_applied: bool = false
var _was_on_floor: bool = true
var _air_time: float = 0.0
var _root_timer: float = 0.0
var _root_escape_progress: int = 0
var _root_escape_required: int = 3
var _root_ring: MeshInstance3D
var _root_label: Label3D
var _landing_marker: Node3D
var _landing_prediction: Dictionary = {}


# Delegated component properties. These preserve the public/dynamic API used
# by DevMode, arenas and older scenes while the values live in components.
var max_hp: float:
	get:
		var component := _get_health()
		return component.max_hp if component != null else float(_pending_delegated.get("max_hp", 100.0))
	set(value):
		_set_delegated("Health", "max_hp", value)

var current_hp: float:
	get:
		var component := _get_health()
		return component.current_hp if component != null else float(_pending_delegated.get("current_hp", 100.0))
	set(value):
		_set_delegated("Health", "current_hp", value)

var invulnerability_duration: float:
	get:
		var component := _get_health()
		return component.invulnerability_duration if component != null else float(_pending_delegated.get("invulnerability_duration", 0.65))
	set(value):
		_set_delegated("Health", "invulnerability_duration", value)

var god_mode: bool:
	get:
		var component := _get_health()
		return component.god_mode if component != null else bool(_pending_delegated.get("god_mode", false))
	set(value):
		_set_delegated("Health", "god_mode", value)

var attack_cooldown: float:
	get:
		var component := _get_weapon()
		return component.attack_cooldown if component != null else float(_pending_delegated.get("attack_cooldown", 0.2))
	set(value):
		_set_delegated("Weapon", "attack_cooldown", value)

var attack_damage: float:
	get:
		var component := _get_weapon()
		return component.attack_damage if component != null else float(_pending_delegated.get("attack_damage", 35.0))
	set(value):
		_set_delegated("Weapon", "attack_damage", value)

var camera_sensitivity: float:
	get:
		var component := _get_camera_rig()
		return component.camera_sensitivity if component != null else float(_pending_delegated.get("camera_sensitivity", 0.003))
	set(value):
		_set_delegated("CameraRig", "camera_sensitivity", value)

var camera_min_pitch: float:
	get:
		var component := _get_camera_rig()
		return component.camera_min_pitch if component != null else float(_pending_delegated.get("camera_min_pitch", -0.85))
	set(value):
		_set_delegated("CameraRig", "camera_min_pitch", value)

var camera_max_pitch: float:
	get:
		var component := _get_camera_rig()
		return component.camera_max_pitch if component != null else float(_pending_delegated.get("camera_max_pitch", 0.35))
	set(value):
		_set_delegated("CameraRig", "camera_max_pitch", value)

var camera_zoom_step: float:
	get:
		var component := _get_camera_rig()
		return component.camera_zoom_step if component != null else float(_pending_delegated.get("camera_zoom_step", 1.0))
	set(value):
		_set_delegated("CameraRig", "camera_zoom_step", value)

var camera_min_distance: float:
	get:
		var component := _get_camera_rig()
		return component.camera_min_distance if component != null else float(_pending_delegated.get("camera_min_distance", 2.5))
	set(value):
		_set_delegated("CameraRig", "camera_min_distance", value)

var camera_max_distance: float:
	get:
		var component := _get_camera_rig()
		return component.camera_max_distance if component != null else float(_pending_delegated.get("camera_max_distance", 20.0))
	set(value):
		_set_delegated("CameraRig", "camera_max_distance", value)

var camera_mode: String:
	get:
		var component := _get_camera_rig()
		return component.camera_mode if component != null else str(_pending_delegated.get("camera_mode", "third_person"))
	set(value):
		var component := _get_camera_rig()
		if component != null:
			component.set_camera_mode(value)
		else:
			_pending_delegated["camera_mode"] = value

var outline_enabled: bool:
	get:
		var component := _get_player_visual()
		return component.outline_enabled if component != null else bool(_pending_delegated.get("outline_enabled", true))
	set(value):
		_set_delegated("PlayerVisual", "outline_enabled", value)

var outline_color: Color:
	get:
		var component := _get_player_visual()
		return component.outline_color if component != null else _pending_delegated.get("outline_color", Color(0.45, 0.95, 1.0, 1.0))
	set(value):
		_set_delegated("PlayerVisual", "outline_color", value)

var outline_thickness: float:
	get:
		var component := _get_player_visual()
		return component.outline_thickness if component != null else float(_pending_delegated.get("outline_thickness", 0.016))
	set(value):
		_set_delegated("PlayerVisual", "outline_thickness", value)

var jump_animation_playing: bool:
	get:
		var component := _get_player_visual()
		return component.jump_animation_playing if component != null else bool(_pending_delegated.get("jump_animation_playing", false))
	set(value):
		_set_delegated("PlayerVisual", "jump_animation_playing", value)


func _ready() -> void:
	add_to_group("player")
	_apply_pending_delegated()
	health.hp_changed.connect(_on_health_hp_changed)
	health.defeated.connect(_on_health_defeated)
	if health.has_signal("damaged"):
		health.damaged.connect(_on_health_damaged)
	if health.has_signal("healed"):
		health.healed.connect(_on_health_healed)
	# As ações de input são definidas no InputMap do project.godot.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_root_feedback()
	_build_landing_preview()
	hp_changed.emit(current_hp, max_hp)


func reset_health() -> void:
	clear_root()
	health.reset_health()


## Prisão temporária (ex.: runas da Serena). O movimento fica preso, mas a
## câmera e o disparo continuam livres. Apertar dash/pulo/movimento
## `escape_inputs` vezes quebra a prisão; dash usado para soltar não desloca.
func apply_root(duration: float = 1.8, escape_inputs: int = 3) -> void:
	if fly_mode or duration <= 0.0:
		return
	_root_timer = maxf(_root_timer, duration)
	_root_escape_required = maxi(1, escape_inputs)
	_root_escape_progress = 0
	_dash_timer = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	_update_root_feedback()
	root_changed.emit(true, _root_escape_progress, _root_escape_required)


func clear_root() -> void:
	var was_rooted := _root_timer > 0.0
	_root_timer = 0.0
	_root_escape_progress = 0
	_update_root_feedback()
	if was_rooted:
		root_changed.emit(false, 0, _root_escape_required)


func is_rooted() -> bool:
	return _root_timer > 0.0


func is_dashing() -> bool:
	return _dash_timer > 0.0


func root_escape_progress() -> int:
	return _root_escape_progress


func root_escape_required() -> int:
	return _root_escape_required


func register_root_escape_input() -> bool:
	if _root_timer <= 0.0:
		return false
	_root_escape_progress += 1
	_update_root_feedback()
	root_changed.emit(true, _root_escape_progress, _root_escape_required)
	if _root_escape_progress >= _root_escape_required:
		clear_root()
		return true
	return false


func take_damage(amount: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	var dash_invulnerable := _dash_timer > dash_duration * (1.0 - clampf(amulet_dash_invulnerable_fraction, 0.0, 1.0))
	health.take_damage(amount, source_pos, self, dash_invulnerable)


func _physics_process(delta: float) -> void:
	health.tick(delta)
	weapon.tick(delta)
	_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	_wall_coyote_timer = maxf(0.0, _wall_coyote_timer - delta)
	_wall_jump_lock_timer = maxf(0.0, _wall_jump_lock_timer - delta)

	var input_manager := get_node_or_null("/root/InputManager")
	var gameplay_allowed := input_manager == null or bool(input_manager.call("gameplay_input_allowed"))
	var settings := get_node_or_null("/root/GameSettings")
	var deadzone := float(settings.call("get_float", "gamepad_deadzone")) if settings != null else 0.18
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back", deadzone) \
		if gameplay_allowed else Vector2.ZERO
	var direction := Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, camera_rig.get_yaw())

	if fly_mode:
		if _root_timer > 0.0:
			clear_root()
		_process_fly_movement(direction, delta)
		_hide_landing_preview()
		return

	if _root_timer > 0.0:
		_root_timer = maxf(0.0, _root_timer - delta)
		var escape_pressed := (
			Input.is_action_just_pressed("dash")
			or Input.is_action_just_pressed("jump")
			or Input.is_action_just_pressed("move_left")
			or Input.is_action_just_pressed("move_right")
			or Input.is_action_just_pressed("move_forward")
			or Input.is_action_just_pressed("move_back")
		)
		if escape_pressed:
			register_root_escape_input()
		if _root_timer > 0.0:
			_jump_buffer_timer = 0.0
			if not is_on_floor():
				velocity.y = maxf(velocity.y - gravity * falling_gravity_multiplier * delta, -max_fall_speed)
			else:
				velocity.y = minf(velocity.y, 0.0)
			velocity.x = 0.0
			velocity.z = 0.0
			_dash_timer = 0.0
			_is_sprinting = false
			if gameplay_allowed and Input.is_action_pressed("primary_attack") and _attack_input_active():
				weapon.try_fire(self, camera_rig.camera, visual, camera_rig.is_first_person())
			var root_was_on_floor := is_on_floor()
			var root_fall_speed := velocity.y
			move_and_slide()
			_handle_landing(root_was_on_floor, root_fall_speed)
			player_visual.update_movement_particles(delta, is_on_floor(), velocity, 0.0, sprint_speed)
			player_visual.update_locomotion(velocity, move_speed, is_on_floor(), delta)
			_update_root_feedback()
			_hide_landing_preview()
			return
		clear_root()

	var on_floor := is_on_floor()
	_coyote_timer = maxf(0.0, _coyote_timer - delta)
	_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
	if on_floor:
		_air_jumps_left = max_air_jumps
		_coyote_timer = coyote_time
		_jump_cut_applied = false
		_air_time = 0.0
	else:
		_air_time += delta

	var on_wall := is_on_wall() and not on_floor
	if on_wall:
		var wn := get_wall_normal()
		wn.y = 0.0
		if wn.length_squared() > 0.01:
			_last_wall_normal = wn.normalized()
			_wall_coyote_timer = wall_coyote_time

	var jump_pressed := gameplay_allowed and Input.is_action_just_pressed("jump")
	if jump_pressed:
		_jump_buffer_timer = jump_buffer_time
	var jumped_this_frame := false
	if _jump_buffer_timer > 0.0:
		if on_floor:
			_perform_ground_jump()
			jumped_this_frame = true
		elif _wall_coyote_timer > 0.0:
			# Parede vence o coyote de chão: sair de uma plataforma encostado
			# numa parede continua sendo wall jump, não pulo comum.
			_perform_wall_jump()
			jumped_this_frame = true
		elif _coyote_timer > 0.0:
			_perform_ground_jump()
			jumped_this_frame = true
		elif jump_pressed and _air_jumps_left > 0:
			# Pulo duplo continua imediato; o buffer cobre o pouso quando
			# ele já foi gasto ou o jogador apertou um instante cedo demais.
			_perform_double_jump(direction)
			jumped_this_frame = true
		if jumped_this_frame:
			_jump_buffer_timer = 0.0
			_coyote_timer = 0.0
			on_floor = false

	# Pulo variável: soltar cedo encurta a subida sem afetar double/wall
	# jump depois que a velocidade já caiu abaixo do limiar.
	if (
		not on_floor
		and not _jump_cut_applied
		and velocity.y > jump_cut_min_velocity
		and not (gameplay_allowed and Input.is_action_pressed("jump"))
	):
		velocity.y *= jump_cut_multiplier
		_jump_cut_applied = true

	if not on_floor:
		velocity.y = maxf(
			velocity.y - gravity * _current_gravity_multiplier(gameplay_allowed) * delta,
			-max_fall_speed
		)
		if on_wall and velocity.y < -wall_slide_max_fall:
			velocity.y = -wall_slide_max_fall
	elif velocity.y < 0.0:
		velocity.y = 0.0

	if gameplay_allowed and Input.is_action_just_pressed("dash") and _dash_cooldown_timer <= 0.0:
		_start_dash(direction)

	_is_sprinting = gameplay_allowed and Input.is_action_pressed("dash") and direction.length_squared() > 0.01 and _dash_timer <= 0.0

	if _dash_timer > 0.0:
		var dash_progress := 1.0 - clampf(_dash_timer / maxf(dash_duration, 0.001), 0.0, 1.0)
		var eased := dash_progress * dash_progress * (3.0 - 2.0 * dash_progress)
		var current_dash_speed := lerpf(dash_start_speed, dash_end_speed, eased)
		# dash_speed continua sendo a média de referência para tuning/DevMode.
		current_dash_speed *= dash_speed / 20.0
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_direction.x * current_dash_speed
		velocity.z = _dash_direction.z * current_dash_speed
	elif _wall_jump_lock_timer <= 0.0:
		_apply_horizontal_movement(direction, on_floor, delta)

	if direction.length_squared() > 0.01 and _wall_jump_lock_timer <= 0.0:
		var target_angle := atan2(direction.x, direction.z)
		player_visual.face_toward(target_angle, turn_speed, delta)
	if camera_rig.is_first_person():
		# Corpo/sombra e dash sem direção seguem a câmera, não o strafe.
		player_visual.set_facing(camera_rig.get_yaw() + PI)

	if gameplay_allowed and Input.is_action_pressed("primary_attack") and _attack_input_active():
		weapon.try_fire(self, camera_rig.camera, visual, camera_rig.is_first_person())

	var fall_speed_before_move := velocity.y
	move_and_slide()
	_handle_landing(on_floor, fall_speed_before_move)
	_was_on_floor = is_on_floor()
	player_visual.update_movement_particles(delta, is_on_floor(), velocity, _dash_timer, sprint_speed)
	player_visual.update_locomotion(velocity, move_speed, is_on_floor(), delta)
	_update_landing_preview(direction, gameplay_allowed)



func _build_landing_preview() -> void:
	_landing_marker = LandingPreviewMarker.new()
	add_child(_landing_marker)


func _hide_landing_preview() -> void:
	_landing_prediction = {}
	if _landing_marker != null:
		_landing_marker.call("hide_marker")


func landing_preview_visible() -> bool:
	return _landing_marker != null and _landing_marker.visible


func landing_preview_position() -> Vector3:
	return _landing_marker.global_position if _landing_marker != null else Vector3.ZERO


func landing_prediction() -> Dictionary:
	return _landing_prediction.duplicate()


func _update_landing_preview(direction: Vector3, gameplay_allowed: bool) -> void:
	var settings := get_node_or_null("/root/GameSettings")
	var enabled := settings == null or bool(settings.call("get_bool", "landing_preview"))
	if (
		not enabled or not gameplay_allowed or fly_mode or _root_timer > 0.0
		or is_on_floor() or current_hp <= 0.0 or get_tree().paused
	):
		_hide_landing_preview()
		return
	_landing_prediction = predict_landing(direction, gameplay_allowed)
	if not bool(_landing_prediction.get("hit", false)):
		_hide_landing_preview()
		return
	var hit_position: Vector3 = _landing_prediction.get("position", global_position)
	var height_above := global_position.y - hit_position.y
	var relevant := height_above > 0.55 or velocity.y < -1.0 or _air_time > 0.18
	if not relevant or float(_landing_prediction.get("time", 0.0)) < 0.10:
		_hide_landing_preview()
		return
	var high_contrast := settings != null and bool(settings.call("get_bool", "high_contrast_telegraphs"))
	_landing_marker.call(
		"show_at", hit_position,
		_landing_prediction.get("normal", Vector3.UP), high_contrast
	)


## Simulação segmentada curta da trajetória atual. Considera velocidade,
## input aéreo mantido, gravidade assimétrica, corte de pulo, dash em curso,
## wall slide e colisões reais por raycast. Não tenta adivinhar um futuro
## double/wall jump que o jogador ainda não apertou.
func predict_landing(direction: Vector3, gameplay_allowed: bool = true) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null:
		return {"hit": false}
	var position_now := global_position
	var velocity_now := velocity
	var dash_remaining := _dash_timer
	var dash_elapsed := maxf(0.0, dash_duration - _dash_timer)
	var jump_cut_done := _jump_cut_applied
	var wall_sliding := is_on_wall() and not is_on_floor()
	var dt := 1.0 / 30.0
	var elapsed := 0.0
	for step in range(76):
		var previous := position_now
		if dash_remaining > 0.0:
			var progress := clampf(dash_elapsed / maxf(dash_duration, 0.001), 0.0, 1.0)
			var eased := progress * progress * (3.0 - 2.0 * progress)
			var dash_now := lerpf(dash_start_speed, dash_end_speed, eased) * dash_speed / 20.0
			velocity_now.x = _dash_direction.x * dash_now
			velocity_now.z = _dash_direction.z * dash_now
			dash_remaining = maxf(0.0, dash_remaining - dt)
			dash_elapsed += dt
		else:
			var env := clampf(environment_speed_multiplier, 0.35, 1.6)
			var sprinting := gameplay_allowed and Input.is_action_pressed("dash")
			var top_speed := (sprint_speed if sprinting else move_speed) * env
			var target := Vector2(direction.x, direction.z) * top_speed
			var current := Vector2(velocity_now.x, velocity_now.z)
			var rate := air_brake
			if direction.length_squared() > 0.01:
				if current.length() > target.length() + 0.5 and current.normalized().dot(target.normalized()) > 0.35:
					rate = 24.0 + current.length() * 0.8
				elif current.length() > 1.0 and current.dot(target) < 0.0:
					rate = air_reverse_acceleration
				else:
					rate = air_acceleration
			var next_horizontal := current.move_toward(target, rate * dt)
			velocity_now.x = next_horizontal.x
			velocity_now.z = next_horizontal.y
		if (
			not jump_cut_done and velocity_now.y > jump_cut_min_velocity
			and not (gameplay_allowed and Input.is_action_pressed("jump"))
		):
			velocity_now.y *= jump_cut_multiplier
			jump_cut_done = true
		var gravity_multiplier := falling_gravity_multiplier
		if velocity_now.y > apex_velocity_threshold:
			gravity_multiplier = rising_gravity_multiplier
		elif absf(velocity_now.y) <= apex_velocity_threshold and gameplay_allowed and Input.is_action_pressed("jump"):
			gravity_multiplier = apex_gravity_multiplier
		velocity_now.y = maxf(
			velocity_now.y - gravity * gravity_multiplier * dt,
			-max_fall_speed
		)
		if wall_sliding and velocity_now.y < -wall_slide_max_fall:
			velocity_now.y = -wall_slide_max_fall
		position_now += velocity_now * dt
		elapsed += dt
		var query := PhysicsRayQueryParameters3D.create(
			previous + Vector3.UP * 0.10,
			position_now + Vector3.UP * 0.02,
			collision_mask,
			[get_rid()]
		)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.get("normal", Vector3.UP)
		var hit_position: Vector3 = hit.get("position", position_now)
		if normal.y >= 0.45 and velocity_now.y <= 1.0:
			return {
				"hit": true,
				"position": Vector3(hit_position.x, hit_position.y - 0.02, hit_position.z),
				"normal": normal,
				"time": elapsed,
			}
		if normal.y < 0.45:
			# Parede/obstáculo: desliza pela superfície e continua a previsão
			# em vez de marcar pouso dentro da parede.
			position_now = hit_position + normal * 0.46
			position_now.y = maxf(position_now.y, previous.y + velocity_now.y * dt)
			var into_wall := velocity_now.dot(normal)
			if into_wall < 0.0:
				velocity_now -= normal * into_wall
			wall_sliding = true
	return {"hit": false, "time": elapsed}

func _current_gravity_multiplier(gameplay_allowed: bool) -> float:
	if velocity.y > apex_velocity_threshold:
		return rising_gravity_multiplier
	if velocity.y < -apex_velocity_threshold:
		return falling_gravity_multiplier
	# Apex breve e controlado; segurar o botão não vira flutuação longa.
	return apex_gravity_multiplier if gameplay_allowed and Input.is_action_pressed("jump") else falling_gravity_multiplier


func _apply_horizontal_movement(direction: Vector3, on_floor: bool, delta: float) -> void:
	var env := clampf(environment_speed_multiplier, 0.35, 1.6)
	var top_speed := (sprint_speed if _is_sprinting else move_speed) * env
	var target := Vector2(direction.x, direction.z) * top_speed
	var current := Vector2(velocity.x, velocity.z)
	var current_speed := current.length()
	var desired_speed := target.length()
	var rate: float
	if direction.length_squared() <= 0.01:
		if on_floor:
			rate = ground_brake + current_speed * current_speed * ground_brake_speed_factor
			# Poça/sombra têm mais aderência ao parar; luz do eclipse, menos.
			rate *= clampf(1.0 / maxf(env, 0.45), 0.9, 1.45)
		else:
			rate = air_brake
	elif current_speed > desired_speed + 0.5 and current.normalized().dot(target.normalized()) > 0.35:
		# Saída do dash, knockback ou reduzir o analógico: morde o excesso
		# sem apagar o momentum de uma vez.
		rate = (52.0 if on_floor else 24.0) + current_speed * 0.8
	elif current_speed > 1.0 and current.dot(target) < 0.0:
		rate = reverse_acceleration if on_floor else air_reverse_acceleration
	elif on_floor and _is_sprinting and current_speed >= move_speed * env * 0.92:
		rate = sprint_acceleration
	else:
		rate = acceleration if on_floor else air_acceleration
		if env < 1.0:
			rate *= lerpf(0.82, 1.0, env)
	# move_toward no vetor inteiro: diagonal e curvas não ganham aceleração
	# extra por componente, uma das fontes da sensação de deslize.
	var next := current.move_toward(target, rate * delta)
	velocity.x = next.x
	velocity.z = next.y


func _perform_ground_jump() -> void:
	velocity.y = jump_velocity
	_jump_cut_applied = false
	player_visual.on_takeoff()
	player_visual.emit_footstep_puff(0.8)
	player_visual.play_jump()
	_play_movement_sfx("jump", 1.0)


func _handle_landing(was_on_floor: bool, fall_speed: float) -> void:
	if was_on_floor or not is_on_floor() or fall_speed > -2.0:
		return
	var impact := absf(fall_speed)
	_air_jumps_left = max_air_jumps
	_jump_cut_applied = false
	player_visual.on_land(impact)
	player_visual.emit_footstep_puff(clampf(0.65 + impact / 14.0, 0.7, 1.7))
	_play_movement_sfx("land", clampf(1.08 - impact / 55.0, 0.78, 1.05))
	if impact > 11.0:
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null and polish.has_method("shake"):
			# Bem abaixo do shake de dano; respeita o slider de acessibilidade.
			polish.call("shake", clampf((impact - 11.0) / 90.0, 0.03, 0.12))


func _play_movement_sfx(sfx_id: String, pitch: float) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", sfx_id, pitch)


func _process_fly_movement(direction: Vector3, delta: float) -> void:
	var input_manager := get_node_or_null("/root/InputManager")
	var gameplay_allowed := input_manager == null or bool(input_manager.call("gameplay_input_allowed"))
	var vertical := 0.0
	if gameplay_allowed and Input.is_action_pressed("jump"):
		vertical += 1.0
	if gameplay_allowed and Input.is_action_pressed("fly_down"):
		vertical -= 1.0

	var speed := fly_speed * (1.8 if Input.is_action_pressed("dash") else 1.0)
	var target_vel := direction * speed + Vector3(0.0, vertical * speed, 0.0)
	velocity = velocity.move_toward(target_vel, 64.0 * delta)

	if direction.length_squared() > 0.01:
		var target_angle := atan2(direction.x, direction.z)
		player_visual.face_toward(target_angle, turn_speed, delta)

	if gameplay_allowed and Input.is_action_pressed("primary_attack") and _attack_input_active():
		weapon.try_fire(self, camera_rig.camera, visual, camera_rig.is_first_person())

	move_and_slide()


## Tiro vale com mouse capturado (teclado/mouse) ou com o gamepad como
## último dispositivo; menus abertos já bloqueiam via gameplay_allowed.
func _attack_input_active() -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return true
	var input_manager := get_node_or_null("/root/InputManager")
	return input_manager != null and bool(input_manager.call("is_gamepad_active"))


func _perform_double_jump(move_dir: Vector3) -> void:
	_air_jumps_left -= 1
	_dash_timer = 0.0
	_wall_jump_lock_timer = 0.0
	velocity.y = double_jump_velocity
	_jump_cut_applied = false
	player_visual.on_takeoff(0.75)
	player_visual.emit_footstep_puff(0.75)
	_play_movement_sfx("jump", 1.12)
	if move_dir.length_squared() > 0.01:
		var air_speed := (sprint_speed if Input.is_action_pressed("dash") else move_speed) * clampf(environment_speed_multiplier, 0.35, 1.6)
		velocity.x = move_dir.x * air_speed
		velocity.z = move_dir.z * air_speed
		player_visual.set_facing(atan2(move_dir.x, move_dir.z))
	player_visual.play_jump(true)


func _perform_wall_jump() -> void:
	_wall_coyote_timer = 0.0
	_wall_jump_lock_timer = wall_jump_lock_time
	_dash_timer = 0.0
	velocity.y = wall_jump_vertical
	_jump_cut_applied = false
	player_visual.on_takeoff(0.85)
	player_visual.emit_footstep_puff(0.8)
	_play_movement_sfx("jump", 0.96)
	velocity.x = _last_wall_normal.x * wall_jump_horizontal
	velocity.z = _last_wall_normal.z * wall_jump_horizontal
	player_visual.set_facing(atan2(_last_wall_normal.x, _last_wall_normal.z))
	player_visual.play_jump()


func _start_dash(move_dir: Vector3) -> void:
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown
	if move_dir.length_squared() > 0.01:
		_dash_direction = move_dir.normalized()
	else:
		var facing := player_visual.get_facing()
		_dash_direction = Vector3(sin(facing), 0.0, cos(facing)).normalized()
	player_visual.start_dash_particles(_dash_direction)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "dash", randf_range(0.95, 1.05))


func _on_health_damaged(amount: float, shield_absorbed: float, source_pos: Vector3 = Vector3.ZERO) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and polish.has_method("directional_damage"):
		polish.call("directional_damage", source_pos, maxf(amount, shield_absorbed))
	if amount <= 0.0 and shield_absorbed > 0.0:
		if audio != null:
			audio.call("play_sfx", "shield_hit")
		if polish != null:
			polish.call("burst", global_position + Vector3.UP * 1.2, Color(0.45, 0.85, 1.0), 0.7)
		return
	if audio != null:
		audio.call("play_sfx", "player_hurt")
	var input_manager := get_node_or_null("/root/InputManager")
	if input_manager != null:
		input_manager.call("vibrate", "damage", clampf(0.5 + amount / 30.0, 0.5, 1.4))
	if polish != null:
		polish.call("flash", Color(1.0, 0.18, 0.12), clampf(0.18 + amount / 90.0, 0.18, 0.5))
		polish.call("shake", clampf(0.18 + amount / 70.0, 0.18, 0.65))
		polish.call("burst", global_position + Vector3.UP * 1.2, Color(1.0, 0.35, 0.28), 0.8)


func _on_health_healed(_amount: float) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "heal")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("burst", global_position + Vector3.UP * 1.1, Color(0.45, 1.0, 0.55), 0.8)


func _build_root_feedback() -> void:
	# Anel de chão permanente (item 18): localiza o jogador no meio da
	# horda. Ciano/branco fino, distinto do anel rosa de prisão (root).
	var ground_ring := MeshInstance3D.new()
	ground_ring.name = "PlayerGroundRing"
	var ground_torus := TorusMesh.new()
	ground_torus.inner_radius = 0.52
	ground_torus.outer_radius = 0.64
	ground_torus.rings = 36
	ground_torus.ring_segments = 6
	ground_ring.mesh = ground_torus
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.55, 0.95, 1.0, 0.55)
	ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ground_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_mat.emission_enabled = true
	ground_mat.emission = Color(0.35, 0.85, 1.0)
	ground_mat.emission_energy_multiplier = 1.2
	ground_ring.material_override = ground_mat
	ground_ring.position = Vector3(0.0, 0.07, 0.0)
	ground_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground_ring)

	_root_ring = MeshInstance3D.new()
	_root_ring.name = "RootRuneRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 36
	torus.ring_segments = 8
	_root_ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.72, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.25, 0.65)
	mat.emission_energy_multiplier = 2.2
	_root_ring.material_override = mat
	_root_ring.position = Vector3(0.0, 0.12, 0.0)
	_root_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_root_ring)

	_root_label = Label3D.new()
	_root_label.name = "RootLabel"
	_root_label.position = Vector3(0.0, 2.65, 0.0)
	_root_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_root_label.no_depth_test = true
	_root_label.font_size = 42
	_root_label.pixel_size = 0.008
	_root_label.modulate = Color(1.0, 0.55, 0.85)
	_root_label.outline_size = 8
	_root_label.outline_modulate = Color(0.08, 0.02, 0.12, 0.9)
	add_child(_root_label)
	_update_root_feedback()


func _update_root_feedback() -> void:
	var active := _root_timer > 0.0
	if _root_ring != null:
		_root_ring.visible = active
		if active:
			var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.012) * 0.06
			_root_ring.scale = Vector3.ONE * pulse
	if _root_label != null:
		# Em primeira pessoa o anel no chão + HUD bastam; o rótulo 3D
		# ficaria colado na câmera.
		_root_label.visible = active and not camera_rig.is_first_person_target()
		if active:
			var input_manager := get_node_or_null("/root/InputManager")
			var escape_prompt := "Dash/Pulo/Mover"
			if input_manager != null:
				escape_prompt = "%s/%s/Mover" % [input_manager.call("prompt", "dash"), input_manager.call("prompt", "jump")]
			_root_label.text = "PRESO! %s %d/%d" % [escape_prompt, _root_escape_progress, _root_escape_required]


func _on_health_hp_changed(new_current_hp: float, new_max_hp: float) -> void:
	hp_changed.emit(new_current_hp, new_max_hp)


func _on_health_defeated() -> void:
	player_defeated.emit()


func _get_health() -> PlayerHealth:
	return get_node_or_null("Health") as PlayerHealth


func _get_camera_rig() -> PlayerCameraRig:
	return get_node_or_null("CameraRig") as PlayerCameraRig


func _get_weapon() -> PlayerWeapon:
	return get_node_or_null("Weapon") as PlayerWeapon


func _get_player_visual() -> PlayerVisual:
	return get_node_or_null("PlayerVisual") as PlayerVisual


func _set_delegated(component_name: String, property_name: String, value: Variant) -> void:
	_pending_delegated[property_name] = value
	var component := get_node_or_null(component_name)
	if component != null:
		component.set(property_name, value)


func _apply_pending_delegated() -> void:
	if _pending_delegated.is_empty():
		return
	var component_by_property := {
		"max_hp": "Health",
		"current_hp": "Health",
		"invulnerability_duration": "Health",
		"god_mode": "Health",
		"attack_cooldown": "Weapon",
		"attack_damage": "Weapon",
		"camera_sensitivity": "CameraRig",
		"camera_min_pitch": "CameraRig",
		"camera_max_pitch": "CameraRig",
		"camera_zoom_step": "CameraRig",
		"camera_min_distance": "CameraRig",
		"camera_max_distance": "CameraRig",
		"outline_enabled": "PlayerVisual",
		"outline_color": "PlayerVisual",
		"outline_thickness": "PlayerVisual",
		"jump_animation_playing": "PlayerVisual",
	}
	for property_name in _pending_delegated:
		var component_name: String = component_by_property.get(property_name, "")
		var component := get_node_or_null(component_name)
		if component != null:
			component.set(property_name, _pending_delegated[property_name])
	if _pending_delegated.has("max_hp") and not _pending_delegated.has("current_hp"):
		health.current_hp = health.max_hp
	if (
		_pending_delegated.has("outline_enabled")
		or _pending_delegated.has("outline_color")
		or _pending_delegated.has("outline_thickness")
	):
		player_visual.apply_stencil_outline()
	_pending_delegated.clear()
