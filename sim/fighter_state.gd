class_name FighterState
extends RefCounted
## The mutable simulation state of one fighter. Plain integer data only,
## so it can be cloned for rollback. Static stats live in FighterData.
## Every new field must be added to clone() and to_array() too.

enum State { IDLE, WALK, AIR, ATTACK, HITSTUN, BLOCK, BLOCKSTUN, KO, DASH, TRANSFORM, DOWN, ROLL, GETUP, THROW, THROWN, WALL_SPLAT, WALL_STAGGER, SIDESTEP }

## Value of `move` / `queued_move` when there is none.
const NO_MOVE: int = -1
## Value of `exo_form` / `exo_choice` when not transformed (neutral form).
const NO_FORM: int = -1

## Feet position, milli-units. y = 0 is the floor.
var pos: Vector3i = Vector3i.ZERO
## Milli-units per tick.
var vel: Vector3i = Vector3i.ZERO
## Yaw index (see FixedMath).
var facing: int = 0
var hp: int = 0
var mana: int = 0
var state: State = State.IDLE
## Ticks spent in the current state, starting at 1 on its first tick.
var state_frame: int = 0
## The move being performed while in ATTACK: an index into FighterData.moves.
var move: int = NO_MOVE
## The next move of a string, pressed during `move` and waiting for its chain frame.
var queued_move: int = NO_MOVE
## Bit i set = this move already hit fighter i (one hit per target per move).
var hit_mask: int = 0
## Length of the current hitstun or blockstun, in ticks after the hit.
var stun_frames: int = 0
## Knockback/pushback slide while in hitstun or blockstun: direction (yaw) and speed (milli-units/tick).
var knockback_dir: int = 0
var knockback_speed: int = 0
## Already launched in the current combo; cleared when hitstun ends.
var launched: bool = false
## Hits taken in the air in the current combo; cleared when hitstun ends.
var juggle_hits: int = 0
## Ticks left to hover at the top of a juggle pop (no gravity once rising stops).
var hover_frames: int = 0
## The current knockdown is hard (a knockdown move): no tech roll on landing.
var hard_knockdown: bool = false
## ROLL: the direction (yaw) and whether it's a tech roll (invincible, ends
## standing) or a ground roll (ends lying down again).
var roll_dir: int = 0
## SIDESTEP: which way it circles the opponent, SIDESTEP_LEFT or SIDESTEP_RIGHT.
const SIDESTEP_LEFT: int = 1
const SIDESTEP_RIGHT: int = -1
var sidestep_side: int = SIDESTEP_LEFT
var roll_tech: bool = false
## Already ground-rolled during this knockdown (only one is allowed).
var ground_rolled: bool = false
## What this jump has used up (AIR_USED_* bits); cleared on landing.
const AIR_USED_ATTACK: int = 1
const AIR_USED_DASH: int = 2
const AIR_USED_SPECIAL: int = 4
var air_used: int = 0
## THROWN: the index of the fighter holding it (-1 otherwise).
var held_by: int = -1
## THROW: the facing at the grab, and the direction (yaw) picked to throw in
## (-1 = none yet).
var throw_from: int = 0
var throw_dir: int = -1
## The direction held when the throw's buttons were pressed (-1 = none). It
## doesn't pick the throw until it is let go or changed.
var throw_carried_dir: int = -1
## THROW and THROWN: the frames (counted from the grab) on which the thrower
## starts turning to throw_dir, and then tosses. 0 = still holding.
var throw_release_frame: int = 0
var throw_toss_frame: int = 0
## Ticks of hitstop left: frozen in place, frame counters paused.
var hitstop: int = 0
## Presses made during hitstop, applied on the first tick after it.
var buffered_presses: int = 0
## Buttons held last tick, used to detect presses.
var prev_buttons: int = 0
## The combo burst hasn't been used yet this round.
var burst_available: bool = true
## The exo-core form the fighter is in (index into FighterData.exo_cores), or
## NO_FORM. Back to NO_FORM every round.
var exo_form: int = NO_FORM
## The form being picked while in TRANSFORM; becomes exo_form when it ends.
var exo_choice: int = NO_FORM
## Ticks spent in the current form, starting at 1 (drives the mana drain).
var exo_frames: int = 0
## The combo being taken: hits so far and the damage they did (counted even
## with damage switched off). Back to 0 once the fighter can act again.
var combo_hits: int = 0
var combo_damage: int = 0
## How the combo being taken was opened (OPENED_*): its first hit (or throw)
## caught the fighter in an attack's startup (COUNTER) or in the recovery of
## an attack or sidestep (PUNISH). Reset with the combo.
const OPENED_NORMAL: int = 0
const OPENED_COUNTER: int = 1
const OPENED_PUNISH: int = 2
var combo_opened: int = OPENED_NORMAL
## WALL_SPLAT / WALL_STAGGER: the direction (yaw) pointing into the wall it hit.
var wall_dir: int = 0
## Which way the head points (yaw) while juggled: set by the hit that starts
## the juggle and kept by later juggle hits, so the body never spins in the
## air. Decides which part of the body meets a wall.
var juggle_yaw: int = 0
## How the last wall impact landed (WALL_HIT_*): head first (WALL_SPLAT,
## sliding down), side on or feet first (WALL_STAGGER). CRUMPLE: staggering,
## then hit straight into the wall, and slumping down it.
const WALL_HIT_HEAD: int = 0
const WALL_HIT_SIDE: int = 1
const WALL_HIT_FEET: int = 2
const WALL_HIT_CRUMPLE: int = 3
var wall_hit: int = WALL_HIT_HEAD
## In hitstun standing, from a wall_splat move: reaching a wall splats it.
var wall_splats: bool = false


func clone() -> FighterState:
	var c := FighterState.new()
	c.pos = pos
	c.vel = vel
	c.facing = facing
	c.hp = hp
	c.mana = mana
	c.state = state
	c.state_frame = state_frame
	c.move = move
	c.queued_move = queued_move
	c.hit_mask = hit_mask
	c.stun_frames = stun_frames
	c.knockback_dir = knockback_dir
	c.knockback_speed = knockback_speed
	c.launched = launched
	c.juggle_hits = juggle_hits
	c.hard_knockdown = hard_knockdown
	c.roll_dir = roll_dir
	c.sidestep_side = sidestep_side
	c.roll_tech = roll_tech
	c.ground_rolled = ground_rolled
	c.held_by = held_by
	c.throw_from = throw_from
	c.throw_dir = throw_dir
	c.throw_carried_dir = throw_carried_dir
	c.throw_release_frame = throw_release_frame
	c.throw_toss_frame = throw_toss_frame
	c.air_used = air_used
	c.hover_frames = hover_frames
	c.prev_buttons = prev_buttons
	c.hitstop = hitstop
	c.buffered_presses = buffered_presses
	c.burst_available = burst_available
	c.exo_form = exo_form
	c.exo_choice = exo_choice
	c.exo_frames = exo_frames
	c.combo_hits = combo_hits
	c.combo_damage = combo_damage
	c.combo_opened = combo_opened
	c.wall_dir = wall_dir
	c.juggle_yaw = juggle_yaw
	c.wall_hit = wall_hit
	c.wall_splats = wall_splats
	return c


## Every field as ints, for comparing states and checksums.
func to_array() -> Array[int]:
	return [
		pos.x, pos.y, pos.z,
		vel.x, vel.y, vel.z,
		facing, hp, mana,
		state, state_frame, move, queued_move, hit_mask,
		stun_frames, knockback_dir, knockback_speed, int(launched), prev_buttons,
		int(burst_available), exo_form, exo_choice, exo_frames, juggle_hits, hover_frames,
		hitstop, buffered_presses, int(hard_knockdown), roll_dir, int(roll_tech), held_by, air_used,
		combo_hits, combo_damage, wall_dir, juggle_yaw, wall_hit, int(ground_rolled),
		int(wall_splats), sidestep_side, combo_opened,
		throw_from, throw_dir, throw_carried_dir, throw_release_frame, throw_toss_frame,
	]
