class_name FollowCamera
extends Camera3D
## Third-person camera that orbits and follows a target node.
## The mouse turns it (Esc frees the mouse, click captures it again).
## Presentation only: it follows the target's drawn position, not the sim.

@export var target: Node3D
@export var distance: float = 6.0
@export var look_height: float = 1.2
## Shifts the view sideways (metres, + = right) so the player stands left of
## centre and doesn't hide what's in front of them. 0 = directly behind.
@export var shoulder_offset: float = 1.4
@export_range(-80.0, 30.0) var start_pitch_degrees: float = -20.0
@export_range(-80.0, 30.0) var min_pitch_degrees: float = -60.0
@export_range(-80.0, 30.0) var max_pitch_degrees: float = 10.0
@export var mouse_sensitivity: float = 0.003
## Higher = the camera catches up with the target faster.
@export var follow_sharpness: float = 12.0

## Camera yaw in radians, same convention as the sim (0 looks toward -Z).
var yaw: float = 0.0
var _pitch: float = 0.0
var _focus: Vector3 = Vector3.ZERO


func _ready() -> void:
	_pitch = deg_to_rad(start_pitch_degrees)
	if target != null:
		_focus = _target_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	var mouse_motion := event as InputEventMouseMotion
	if mouse_motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = wrapf(yaw - mouse_motion.relative.x * mouse_sensitivity, -PI, PI)
		_pitch = clampf(_pitch - mouse_motion.relative.y * mouse_sensitivity,
				deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if target == null:
		return
	_focus = _focus.lerp(_target_focus(), 1.0 - exp(-follow_sharpness * delta))
	var offset: Vector3 = Basis.from_euler(Vector3(_pitch, yaw, 0.0)) * Vector3.BACK
	var right: Vector3 = Basis(Vector3.UP, yaw) * Vector3.RIGHT
	var look_point: Vector3 = _focus + right * shoulder_offset
	global_position = look_point + offset * distance
	look_at(look_point)


func _target_focus() -> Vector3:
	return target.global_position + Vector3.UP * look_height
