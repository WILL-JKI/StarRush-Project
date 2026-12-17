extends Node

@export var camera_sensitivity: float = 0.003
@export var camera_min_pitch: float = -0.85
@export var camera_max_pitch: float = 0.35
@export var camera_zoom_step: float = 1.0
@export var camera_min_distance: float = 2.5
@export var camera_max_distance: float = 20.0

@onready var camera_pivot: Node3D = $"../CameraPivot"
@onready var camera_arm: SpringArm3D = $"../CameraPivot/SpringArm3D"
@onready var camera: Camera3D = $"../CameraPivot/SpringArm3D/Camera3D"


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func get_yaw() -> float:
	return camera_pivot.rotation.y


func apply_mouse_motion(relative: Vector2) -> void:
	camera_pivot.rotation.y -= relative.x * camera_sensitivity
	camera_pivot.rotation.x = clampf(
		camera_pivot.rotation.x - relative.y * camera_sensitivity,
		camera_min_pitch,
		camera_max_pitch
	)


func zoom_in() -> void:
	camera_arm.spring_length = maxf(
		camera_min_distance,
		camera_arm.spring_length - camera_zoom_step
	)


func zoom_out() -> void:
	camera_arm.spring_length = minf(
		camera_max_distance,
		camera_arm.spring_length + camera_zoom_step
	)


func toggle_mouse_capture() -> void:
	Input.mouse_mode = (
		Input.MOUSE_MODE_VISIBLE
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		else Input.MOUSE_MODE_CAPTURED
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		apply_mouse_motion(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_out()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		toggle_mouse_capture()
