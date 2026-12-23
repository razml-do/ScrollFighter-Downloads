class_name InputFrame
extends RefCounted
## One player's input for one tick. This is everything the sim knows about
## input, and what would be sent over the network for rollback.
## Buttons are the held state; the sim detects presses itself.

const BUTTON_JUMP: int = 1 << 0
const BUTTON_PUNCH: int = 1 << 1
const BUTTON_KICK: int = 1 << 2
const BUTTON_BLOCK: int = 1 << 3
## The scroll's Special Attack.
const BUTTON_SPECIAL: int = 1 << 4
## The scroll's Special Movement (the dash).
const BUTTON_DASH: int = 1 << 5
## The exo-core button: transform, and the modifier for the exo abilities.
const BUTTON_CORE: int = 1 << 6

## Not buttons: bits the sim puts in its per-tick "pressed" mask (never in
## `buttons`) when Special Attack / Special Movement is pressed while Core is
## held. Those presses then don't count as the plain buttons.
const PRESS_EXO_1: int = 1 << 16
const PRESS_EXO_2: int = 1 << 17

## World-space move direction as a yaw index (0..FixedMath.YAW_STEPS - 1).
## Only meaningful when `moving` is true.
var move_dir: int = 0
var moving: bool = false
var buttons: int = 0


func _init(p_moving: bool = false, p_move_dir: int = 0, p_buttons: int = 0) -> void:
	moving = p_moving
	move_dir = FixedMath.wrap_yaw(p_move_dir)
	buttons = p_buttons


## The combo burst input: Special Attack and Special Movement both held,
## with at least one of them pressed this tick (so they needn't land on the
## same tick). `pressed` = buttons newly pressed this tick.
func is_burst(pressed: int) -> bool:
	var both: int = BUTTON_SPECIAL | BUTTON_DASH
	return (buttons & both) == both and (pressed & both) != 0


## The Punch + Kick input: Punch and Kick both held, with at least one of
## them pressed this tick.
func is_punch_kick(pressed: int) -> bool:
	var both: int = BUTTON_PUNCH | BUTTON_KICK
	return (buttons & both) == both and (pressed & both) != 0


## True if every button in `combo` is held and at least one of them was
## pressed this tick (they needn't land on the same tick).
func is_combo(pressed: int, combo: int) -> bool:
	return combo != 0 and (buttons & combo) == combo and (pressed & combo) != 0


## Buttons newly pressed this tick, given last tick's held buttons. With Core
## held, Special Attack and Special Movement become PRESS_EXO_1 / PRESS_EXO_2.
func presses(prev_buttons: int) -> int:
	var pressed: int = buttons & ~prev_buttons
	if is_held(BUTTON_CORE):
		if (pressed & BUTTON_SPECIAL) != 0:
			pressed = (pressed & ~BUTTON_SPECIAL) | PRESS_EXO_1
		if (pressed & BUTTON_DASH) != 0:
			pressed = (pressed & ~BUTTON_DASH) | PRESS_EXO_2
	return pressed


func is_held(button: int) -> bool:
	return (buttons & button) != 0
