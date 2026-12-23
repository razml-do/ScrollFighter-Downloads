class_name ScrollData
extends Resource
## A martial arts scroll: what the Special Attack and Special Movement
## buttons do. Equipped on a fighter through FighterData.scroll.
## Units: milli-units (1000 = 1 m), ticks at 60 Hz.

@export var display_name: String = ""

@export_group("Special Attack")
## Started by Special Attack from neutral, or by cancelling a move that allows
## it (MoveData.special_cancel_window_end). If it fires a projectile, it can't
## be started while that fighter's previous projectile is still out.
@export var special_attack: MoveData
## Every move this scroll adds. Their ids follow on from FighterData.moves.
@export var moves: Array[MoveData] = []

## Special Attack in a jump: this move (an air_move). Must be in `moves`.
## Optional. Like the ground one, it can't start while a projectile is out.
@export var air_special: MoveData

@export_group("Punch + Kick")
## Started by Punch and Kick pressed together from neutral (up to a tick
## apart). Must be in `moves`. Optional.
@export var punch_kick_attack: MoveData

@export_group("Special Movement: dash")
## Ground dash in the held direction (or forward if none is held). Facing
## snaps to the dash direction.
@export var dash_speed: int = 250
## Ticks the dash waits before it travels. Punch / Kick pressed in them (or
## on the same tick as Special Movement) makes a sidestep instead.
@export_range(0, 10) var dash_startup_frames: int = 2
## Ticks spent travelling at dash_speed.
@export_range(1, 60) var dash_frames: int = 10
## Ticks standing still after the travel. Attacks can be started during
## recovery; walking, jumping, blocking and dashing again can't.
@export_range(0, 60) var dash_recovery: int = 8
## Punch pressed during the dash after its startup (travel or recovery)
## cancels it into this move, e.g. a lunging launcher. Must be in `moves`. Optional.
@export var dash_attack: MoveData
## Kick pressed during the dash after its startup cancels it into this move, e.g. a kick that
## pushes the opponent away. Must be in `moves`. Optional.
@export var dash_kick_attack: MoveData


@export_group("Special Movement: sidestep")
## Special Movement + Punch steps left, + Kick steps right (pressed together,
## or within dash_startup_frames of each other), relative to the line to the
## opponent. The fighter circles the opponent at the same distance, facing
## it all the way, so straight attacks (tracking 0) aimed where it stood miss.
## Not invulnerable, but while circling (not in the recovery) the hurtbox
## is narrower: see sidestep_hurtbox_cut.
@export var sidestep_speed: int = 110
## Ticks spent circling at sidestep_speed.
@export_range(1, 60) var sidestep_frames: int = 11
## Ticks standing still after it. Attacks can be started during recovery;
## walking, blocking, dashing and jumping can't.
@export_range(0, 60) var sidestep_recovery: int = 8
## While circling, this percent of the body's width is taken off the
## hurtbox on the side it steps away from (the leading edge stays put), so
## attacks aimed where it was need to be more accurate. 0 = the full body,
## 100 = nothing left (fully invincible).
@export_range(0, 100) var sidestep_hurtbox_cut: int = 25


@export_group("Special Movement: air dash")
## Special Movement in a jump, once per jump: hangs (no gravity) and dashes
## in the held direction (or forward) for air_dash_frames, then falls,
## carrying air_dash_end_speed. Punch / Kick during it starts that air attack.
@export var air_dash_speed: int = 200
@export_range(1, 60) var air_dash_frames: int = 10
@export var air_dash_end_speed: int = 60


func dash_total_frames() -> int:
	return dash_startup_frames + dash_frames + dash_recovery


func sidestep_total_frames() -> int:
	return sidestep_frames + sidestep_recovery
