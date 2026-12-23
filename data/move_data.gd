class_name MoveData
extends Resource
## Frame data for one attack. All frame counts are 60 Hz sim ticks.
## A move's frames are numbered from 1 (its first tick).
## Frames 1..startup are startup, the next `active` frames are active,
## and the following `recovery` frames are recovery.
## Example: startup 5, active 3 -> the hitbox exists on frames 6, 7 and 8.
##
## Strings: pressing punch/kick during this move queues next_on_punch /
## next_on_kick (presses up to chain_window_end are remembered). The queued
## move replaces this one on chain_frame, or straight away if the press comes
## after chain_frame. Strings chain whether or not this move hit.
##
## Special cancel: pressing Special Attack up to special_cancel_window_end
## queues the scroll's special attack, which replaces this move on
## special_cancel_frame (or straight away if pressed after it).
##
## Exo cancel: once this move has hit or been blocked, an exo-core ability
## (Core + Special Attack / Special Movement) replaces it straight away, up to
## exo_cancel_window_end.

@export var move_name: StringName = &""

@export_group("Frame data")
@export_range(1, 120) var startup: int = 5
@export_range(1, 120) var active: int = 3
@export_range(0, 120) var recovery: int = 12

## Mana spent when the move starts; it can't start without that much.
@export_range(0, 1000) var mana_cost: int = 0

## Step-in: how far the attacker moves forward over the startup frames
## (milli-units), so strings connect more easily. Stops at the opponent's body.
@export_range(0, 3000) var advance: int = 0

## An air move (started in a jump): keeps the jump's momentum and falls
## under gravity; landing ends it at once. See also `hang`.
@export var air_move: bool = false
## While this move plays the fighter stops and hangs in the air (no
## gravity), then falls once it ends.
@export var hang: bool = false

## A rising ground move (an uppercut that leaves the floor): on its first
## active frame the fighter jumps at rise_velocity, drifting forward at
## rise_forward per tick, and falls under normal gravity. However long the
## fall takes, landing starts its last landing_recovery frames. 0 = stays on
## the ground.
@export var rise_velocity: int = 0
@export var rise_forward: int = 0
@export_range(0, 120) var landing_recovery: int = 0

## Tracking: on each startup frame the attacker turns toward the opponent
## by up to this many yaw steps (of 1024 per turn), so the move follows a
## sidestep. 0 = a straight move, locked where it started.
@export_range(0, 512) var tracking: int = 0

@export_group("On hit")
## Hitstop: on a melee hit both fighters freeze this many ticks (a projectile
## hit freezes only the target). Sells the impact; frame advantage is kept.
@export_range(0, 60) var hitstop: int = 8
@export var damage: int = 50
@export_range(0, 120) var hitstun: int = 18
## Initial horizontal speed given to the target, in milli-units per tick,
## along the attacker's facing.
@export var knockback_speed: int = 60
@export var mana_on_hit: int = 10
## Upward speed given to a grounded target, in milli-units per tick
## (0 = no launch). A fighter can only be launched once per combo.
@export var launch_velocity: int = 0
## A juggle hit (target already in the air) pops the target up to the
## target's juggle_height plus this many milli-units, from wherever it is
## (a low target gets a bigger pop, one already that high gets none): the
## juggle force. The target floats down between hits and each hit knocks it
## back up, so it doesn't sink while the hits keep coming. 0 = no lift. Stops after the
## target's max_juggle_hits.
@export var juggle_lift: int = 0
## Horizontal speed a juggle hit gives the target (instead of
## knockback_speed), bled off by the target's air_friction. Juggles end when
## this carry outpaces the attacker's step-in and the target drifts out of reach.
@export var juggle_push: int = 0
## The juggle push is always exactly juggle_push: the target's
## juggle_push_growth doesn't add to it, so the move carries a juggled target
## the same distance however long the combo. For push moves (kicks), to stop
## huge wall carries.
@export var fixed_juggle_push: bool = false
## After a juggle hit's pop reaches its top, the target hangs there this
## many ticks before it starts to fall. 0 for a plain floaty arc.
@export_range(0, 120) var juggle_hover: int = 0

## Can hit a fighter lying on the ground (down attacks). Other moves pass
## over a downed body.
@export var hits_downed: bool = false
## Hard knockdown on hit: a standing target is knocked flat at once; a
## juggled one is slammed down at spike_velocity. Either way it can't tech
## roll on landing.
@export var knockdown: bool = false
## Wall ender: on a fighter splatted on a wall, bounces it back off the wall
## (towards the attacker) into a juggle, whatever the hit's angle.
@export var wall_bound: bool = false
## A standing target this knocks back into a wall splats on it (juggled
## targets always do). Reaching no wall, it just recovers from its hitstun.
@export var wall_splat: bool = false
## Downward speed (milli-units per tick) a knockdown hit gives a target in
## the air.
@export var spike_velocity: int = 0

## Knock the target straight away from the attacker instead of along the
## attacker's facing (for moves that hit all around, like the burst).
@export var knockback_away: bool = false

@export_group("On block")
## Hitstop when blocked (usually shorter than on hit).
@export_range(0, 60) var block_hitstop: int = 5
## Ticks the defender is stuck after blocking. Frame advantage on block is
## blockstun - (frames left in this move after the hit frame).
@export_range(0, 120) var blockstun: int = 10
## Damage dealt through a block. It can never take the defender's last HP.
## Only special moves (scroll and exo-core) deal chip; normals must be 0.
@export var chip_damage: int = 0
## Initial speed the defender slides back at, along the attacker's facing.
@export var block_pushback_speed: int = 30
@export var mana_on_block: int = 5

@export_group("Hitbox")
## A melee hitbox, present on every active frame. A move has a hitbox, a
## projectile, or both.
@export var hitbox: HitboxData
## Fired on the first active frame. Its hits use this move's on-hit and
## on-block values.
@export var projectile: ProjectileData

@export_group("Throw")
## A throw is started by these buttons pressed together; 0 = not a throw.
## Its hitbox grabs instead of hitting: it reaches a grounded opponent who
## isn't stunned or downed, guarding or not. A whiff plays the move's normal
## startup / active / recovery.
## Hold: the defender is pulled in to throw_hold_distance and lifted
## throw_lift, for up to throw_hold_frames. In the first throw_break_window
## frames the defender can break it with the throw's buttons (both pushed
## apart, no damage). A direction pressed by the thrower picks where to throw
## (remembered if pressed during the break window); if none comes, it's
## thrown at the end of the hold, straight ahead.
## Release: the thrower turns to that direction with the defender (half a
## turn takes throw_turn_frames), then tosses them throw_distance away, along
## an arc throw_arc_height high, over throw_toss_frames. They land taking
## `damage` and a hard knockdown; the thrower recovers throw_recovery frames later.
@export_flags("Jump", "Punch", "Kick", "Block", "Special", "Dash", "Core") var throw_input: int = 0
## Where the held defender is, in front of the thrower (milli-units).
@export var throw_hold_distance: int = 650
@export_range(1, 120) var throw_break_window: int = 18
@export_range(1, 240) var throw_hold_frames: int = 90
@export_range(0, 120) var throw_turn_frames: int = 14
@export_range(1, 120) var throw_toss_frames: int = 16
@export var throw_distance: int = 1300
## How high the defender is lifted during the hold.
@export var throw_lift: int = 0
## Height of the toss arc's top (milli-units).
@export var throw_arc_height: int = 900
@export_range(0, 120) var throw_recovery: int = 16
## A break pushes both apart at this speed, stuck for throw_break_stun ticks.
@export var throw_break_pushback: int = 80
@export_range(0, 120) var throw_break_stun: int = 18

@export_group("Invulnerability")
## Frames 1..invulnerable_frames of this move can't be hit by anything.
@export_range(0, 120) var invulnerable_frames: int = 0

@export_group("String")
@export var next_on_punch: MoveData
@export var next_on_kick: MoveData
## First frame of this move that the next move in the string replaces.
@export_range(1, 240) var chain_frame: int = 1
## Last frame on which a press continues the string.
@export_range(0, 240) var chain_window_end: int = 0

@export_group("Special cancel")
## First frame the scroll's special attack can replace this move.
@export_range(1, 240) var special_cancel_frame: int = 1
## Last frame on which Special Attack cancels into it (0 = can't cancel).
@export_range(0, 240) var special_cancel_window_end: int = 0

@export_group("Exo cancel")
## Last frame on which an exo-core ability cancels this move, once it has
## connected (0 = can't cancel).
@export_range(0, 240) var exo_cancel_window_end: int = 0


func total_frames() -> int:
	return startup + active + recovery


## Forward movement on this frame of the move (milli-units): `advance`
## spread evenly over the startup frames, exact in integers.
func advance_on_frame(frame: int) -> int:
	if advance <= 0 or frame < 1 or frame > startup:
		return 0
	return advance * frame / startup - advance * (frame - 1) / startup


func is_rising() -> bool:
	return rise_velocity > 0


## A rising move's last frame before its landing recovery: it waits there
## until the fighter lands.
func last_air_frame() -> int:
	return total_frames() - landing_recovery


func is_throw() -> bool:
	return throw_input != 0


func is_active_frame(frame: int) -> bool:
	return frame > startup and frame <= startup + active


## The frame the projectile spawns on: the first active frame.
func projectile_frame() -> int:
	return startup + 1


func has_chain() -> bool:
	return next_on_punch != null or next_on_kick != null


## The move a press during this move chains into, or null.
func chain_for(pressed_buttons: int) -> MoveData:
	if (pressed_buttons & InputFrame.BUTTON_PUNCH) != 0 and next_on_punch != null:
		return next_on_punch
	if (pressed_buttons & InputFrame.BUTTON_KICK) != 0 and next_on_kick != null:
		return next_on_kick
	return null
