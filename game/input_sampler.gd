class_name InputSampler
extends RefCounted
## Turns the local keyboard/mouse state into an InputFrame.
## This is the only place where the camera affects input: WASD is
## converted from camera space into a world-space move direction here,
## so the sim never needs to know about the camera.

const DEADZONE: float = 0.2


static func sample(camera_yaw: float) -> InputFrame:
	# x = right, y = forward, both relative to the camera.
	var stick: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward", DEADZONE)
	var moving: bool = stick != Vector2.ZERO
	var move_dir: int = stick_to_yaw(camera_yaw, stick) if moving else 0

	var buttons: int = 0
	if Input.is_action_pressed(&"jump"):
		buttons |= InputFrame.BUTTON_JUMP
	if Input.is_action_pressed(&"punch"):
		buttons |= InputFrame.BUTTON_PUNCH
	if Input.is_action_pressed(&"kick"):
		buttons |= InputFrame.BUTTON_KICK
	if Input.is_action_pressed(&"block"):
		buttons |= InputFrame.BUTTON_BLOCK
	if Input.is_action_pressed(&"special_attack"):
		buttons |= InputFrame.BUTTON_SPECIAL
	if Input.is_action_pressed(&"special_move"):
		buttons |= InputFrame.BUTTON_DASH
	if Input.is_action_pressed(&"exo_core"):
		buttons |= InputFrame.BUTTON_CORE

	return InputFrame.new(moving, move_dir, buttons)


## World-space yaw index for a camera-relative stick (x = right, y = forward).
## Yaw grows counter-clockwise seen from above, so "right" is -90 degrees.
static func stick_to_yaw(camera_yaw: float, stick: Vector2) -> int:
	return FixedMath.radians_to_yaw(camera_yaw + atan2(-stick.x, stick.y))
