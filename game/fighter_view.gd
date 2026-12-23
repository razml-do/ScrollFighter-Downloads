class_name FighterView
extends Node3D
## Shows one fighter as a posed Mannequin. Receives a FighterState after
## every sim tick and smoothly interpolates between the last two ticks when
## drawing, so movement looks smooth on screens faster than 60 Hz. The pose
## comes from the sim state (PoseLibrary) and eases toward each new one.
## Never writes to the sim.

@export var body_color: Color = Color(0.8, 0.8, 0.8)
@export var hitstun_color: Color = Color(0.95, 0.2, 0.15)
@export var block_color: Color = Color(0.55, 0.85, 0.6)
@export var blockstun_color: Color = Color(1.0, 0.95, 0.5)
@export var ko_color: Color = Color(0.6, 0.35, 0.75)
@export var dash_color: Color = Color(0.55, 0.9, 1.0)
@export var burst_color: Color = Color(1.0, 1.0, 1.0)
## Lying down / ground roll, tech roll (invincible) and getting up.
@export var down_color: Color = Color(0.7, 0.4, 0.35)
@export var tech_color: Color = Color(0.9, 0.95, 1.0)
@export var getup_color: Color = Color(0.85, 0.6, 0.5)
## While transforming, before the form is revealed.
@export var transform_color: Color = Color(0.35, 0.35, 0.4)
## Per exo-core form (form 1, form 2): the tint once revealed and transformed.
@export var form_colors: Array[Color] = [Color(0.95, 0.55, 0.15), Color(0.3, 0.5, 1.0)]

## A jump larger than this between two ticks (metres) is a teleport, such as a
## round reset: drawn as a snap instead of a one-tick slide.
const SNAP_DISTANCE: float = 2.0
## How far a juggled fighter leans back (radians; PI/2 = flat), and how fast
## the lean eases in and out (radians per second).
const JUGGLE_TILT: float = PI / 2.0
const TILT_SPEED: float = 9.0
## Staggering by a wall: the lean away from it (radians) and how much it
## wobbles about that.
const STAGGER_LEAN: float = 0.14
const STAGGER_WOBBLE: float = 0.08
## Crumpling (fractions of the crumple): shoved into the wall until
## CRUMPLE_PRESS_END, leaning in up to CRUMPLE_PRESS_LEAN radians; slumps,
## and from CRUMPLE_TIP_FROM tips over flat away from the wall.
const CRUMPLE_PRESS_END: float = 0.25
const CRUMPLE_PRESS_LEAN: float = 0.2
const CRUMPLE_TIP_FROM: float = 0.6
## How fast the shown pose catches up with the sim's (per second; higher =
## snappier). Strikes are only a few ticks long, so this is fast.
const POSE_SPEED: float = 30.0
## Height of a lying body's centre above the floor (metres).
const LIE_HEIGHT: float = 0.13
## Walk cycle: radians of stride per metre walked.
const STRIDE: float = 5.5
## Rolling: the curled-up body's radius (metres), which sets how many turns
## a roll makes for its distance, and the fraction of a tech roll left when
## it starts coming up onto its feet.
const ROLL_RADIUS: float = 0.3
const TECH_RISE_FROM: float = 0.6

var _prev_pos: Vector3 = Vector3.ZERO
var _cur_pos: Vector3 = Vector3.ZERO
var _prev_yaw: float = 0.0
var _cur_yaw: float = 0.0
var _has_state: bool = false
var _data: FighterData
var _body_rest: Vector3 = Vector3.ZERO
var _radius: float = 0.0
## Juggle lean: current and target angle, and which way the head tips,
## relative to the fighter's facing (0 = backwards). The body only tips over;
## it never turns, so the fighter keeps facing the way it did.
var _tilt: float = 0.0
var _tilt_target: float = 0.0
var _tilt_yaw: float = 0.0
var _down: bool = false
## The figure (in place of the old capsule), and its shown / wanted pose.
var _body: Mannequin
var _pose: Dictionary = {}
var _target_pose: Dictionary = {}
## The pose an attack winds up from: the stance, or (chained out of another
## attack or a dash) whatever the body was showing, so strings flow.
var _attack_from: Dictionary = {}
var _last_state: FighterState.State = FighterState.State.IDLE
var _walk_phase: float = 0.0
## The roll being shown (ROLL state): its tick, length, kind, and direction
## relative to the facing (radians).
var _rolling: bool = false
var _roll_frame: int = 0
var _roll_frames: int = 1
var _roll_tech: bool = false
var _roll_rel: float = 0.0

@onready var _capsule: MeshInstance3D = $Body
@onready var _nose: MeshInstance3D = $Nose


## Builds the figure to match the fighter's hurtbox.
func setup(data: FighterData) -> void:
	var radius: float = FixedMath.to_metres(data.hurtbox_radius)
	var height: float = FixedMath.to_metres(data.hurtbox_height)
	_capsule.visible = false
	_nose.visible = false
	_body = Mannequin.new()
	add_child(_body)
	_body.build(height, radius)
	_body.position = Vector3(0.0, height * 0.5, 0.0)
	_body_rest = _body.position
	_radius = radius
	_body.set_color(body_color)
	_pose = PoseLibrary.stance()
	_target_pose = _pose
	_body.apply(_pose)
	_data = data


## Called by Match after each sim tick.
func push_state(state: FighterState) -> void:
	var pos: Vector3 = FixedMath.to_vector3(state.pos)
	var yaw: float = FixedMath.yaw_to_radians(state.facing)
	if _has_state and _cur_pos.distance_to(pos) < SNAP_DISTANCE:
		_prev_pos = _cur_pos
		_prev_yaw = _cur_yaw
	else:
		_prev_pos = pos
		_prev_yaw = yaw
		_has_state = true
	if state.state == FighterState.State.WALK:
		_walk_phase += Vector2(pos.x - _cur_pos.x, pos.z - _cur_pos.z).length() * STRIDE
	_cur_pos = pos
	_cur_yaw = yaw
	_update_knockdown(state)
	if _body != null:
		_update_attack_from(state)
		_target_pose = _pose_for(state)
		_body.set_color(burst_color if _is_bursting(state) else _color_for(state))


## On an attack's first frame, picks the pose it winds up from.
func _update_attack_from(state: FighterState) -> void:
	if state.state == FighterState.State.ATTACK and state.state_frame <= 1:
		var flows: bool = (_last_state == FighterState.State.ATTACK or _last_state == FighterState.State.DASH
				or _last_state == FighterState.State.SIDESTEP)
		_attack_from = _pose if flows else {}
	_last_state = state.state


## A thrown fighter stays upright while held, and tips over once tossed.
func _is_tossed(state: FighterState) -> bool:
	return state.throw_toss_frame > 0 and state.state_frame >= state.throw_toss_frame


## The form to show: the current one, or while transforming the chosen one
## once it's revealed. NO_FORM = neutral or not revealed yet.
func _shown_form(state: FighterState) -> int:
	if state.state == FighterState.State.TRANSFORM:
		return state.exo_choice if state.state_frame >= _data.transform_reveal_frame() else FighterState.NO_FORM
	return state.exo_form


## Placeholder knockdown visual: knocked out, lying down or rolling, the
## capsule lies flat on its back; getting up, it rises over getup_frames. In
## the air in hitstun it leans back toward where it's being knocked, so it
## floats.
func _update_knockdown(state: FighterState) -> void:
	var lying: bool = state.state == FighterState.State.KO or state.state == FighterState.State.DOWN
	_down = lying and state.pos.y == 0
	_rolling = state.state == FighterState.State.ROLL and _data != null
	if _rolling:
		_roll_frame = state.state_frame
		_roll_tech = state.roll_tech
		_roll_frames = maxi(1, _data.tech_roll_frames if state.roll_tech else _data.ground_roll_frames)
		_roll_rel = FixedMath.yaw_to_radians(state.roll_dir) - FixedMath.yaw_to_radians(state.facing)
		_tilt = 0.0
		_tilt_target = 0.0
	var rise: int = _rise_frames(state)
	if rise > 0:
		# Rising (getting up, or the get-up attack's startup): from flat to
		# upright.
		var left: float = 1.0 - float(state.state_frame) / float(rise)
		_tilt = JUGGLE_TILT * clampf(left, 0.0, 1.0)
		_tilt_target = _tilt
		_tilt_yaw = 0.0  # The same way it lay.
	var juggled: bool = (state.state == FighterState.State.HITSTUN or state.state == FighterState.State.KO
			or (state.state == FighterState.State.THROWN and _is_tossed(state))) and state.pos.y > 0
	if rise == 0:
		_tilt_target = JUGGLE_TILT if juggled else 0.0
	if juggled:
		# The head points the way the juggle started (juggle_yaw): a hit from
		# the front lays it on its back, facing the attacker, feet towards them.
		_tilt_yaw = _head_toward(state, state.juggle_yaw)
	if state.state == FighterState.State.WALL_SPLAT:
		# Head into the wall, swinging up until the back is flat against it.
		_tilt_yaw = 0.0
	elif state.state == FighterState.State.WALL_STAGGER:
		_update_wall_stagger(state)
	if _down:
		_tilt = 0.0
		_body.rotation = Vector3(PI / 2.0, 0.0, 0.0)  # On its back, head away from the feet.
		_body.position = Vector3(0.0, LIE_HEIGHT, _body_rest.y)
	else:
		_body.position = _body_rest


## _tilt_yaw that tips the head towards world yaw `yaw`.
func _head_toward(state: FighterState, yaw: int) -> float:
	return FixedMath.yaw_to_radians(yaw) - FixedMath.yaw_to_radians(state.facing) + PI


## Side-on or feet-first by a wall. Still dropping: swings upright from the
## juggle lean. Then teeters, leaning a little away from the wall, and at the
## end topples over away from it (gathering speed) to lie flat.
func _update_wall_stagger(state: FighterState) -> void:
	if state.wall_hit == FighterState.WALL_HIT_CRUMPLE:
		# Shoved into the wall (a quick lean in), then slumping down it and
		# tipping over away from it at the end.
		var t: float = _crumple_t(state)
		if t < CRUMPLE_PRESS_END:
			_tilt_yaw = _head_toward(state, state.wall_dir)
			_tilt_target = CRUMPLE_PRESS_LEAN * sin(PI * t / CRUMPLE_PRESS_END)
		else:
			_tilt_yaw = _head_toward(state, state.wall_dir + FixedMath.YAW_HALF)
			var u: float = clampf((t - CRUMPLE_TIP_FROM) / (1.0 - CRUMPLE_TIP_FROM), 0.0, 1.0)
			_tilt_target = JUGGLE_TILT * u * u
			if u > 0.0:
				_tilt = _tilt_target
		return
	if state.pos.y > 0:
		_tilt_yaw = _head_toward(state, state.juggle_yaw)
		_tilt_target = 0.0
		return
	_tilt_yaw = _head_toward(state, state.wall_dir + FixedMath.YAW_HALF)
	var falling: int = state.state_frame - state.stun_frames
	if falling < 0:
		_tilt_target = STAGGER_LEAN + STAGGER_WOBBLE * sin(state.state_frame * 0.45)
	else:
		var t: float = clampf(float(falling) / float(maxi(1, _data.wall_fall_frames)), 0.0, 1.0)
		_tilt_target = lerpf(STAGGER_LEAN, JUGGLE_TILT, t * t)
		_tilt = _tilt_target  # Toppling follows the sim exactly, no easing lag.


## How far through its crumple a fighter is, 0..1.
func _crumple_t(state: FighterState) -> float:
	return clampf(float(state.state_frame) / float(maxi(1, _data.wall_crumple_frames)), 0.0, 1.0)


## Ticks over which the fighter rises from flat, if it's rising now (getting
## up, or in the get-up attack's startup), else 0.
func _rise_frames(state: FighterState) -> int:
	if _data == null:
		return 0
	if state.state == FighterState.State.GETUP:
		return maxi(1, _data.getup_frames)
	if (state.state == FighterState.State.ATTACK and _data.getup_attack != null
			and state.move == _data.move_id(_data.getup_attack) and state.state_frame <= _data.getup_attack.startup):
		return maxi(1, _data.getup_attack.startup)
	return 0


## The pose for the fighter's sim state.
func _pose_for(state: FighterState) -> Dictionary:
	var airborne: bool = state.pos.y > 0
	match state.state:
		FighterState.State.WALK:
			return PoseLibrary.walk(_walk_phase)
		FighterState.State.AIR:
			return PoseLibrary.airborne()
		FighterState.State.ATTACK:
			var move: MoveData = _data.get_move(state.move)
			return PoseLibrary.attack_pose(move, state.state_frame, _attack_from) if move != null else PoseLibrary.stance()
		FighterState.State.HITSTUN:
			return PoseLibrary.juggled() if airborne else PoseLibrary.hitstun()
		FighterState.State.BLOCK:
			return PoseLibrary.guard()
		FighterState.State.BLOCKSTUN:
			return PoseLibrary.blockstun()
		FighterState.State.KO:
			return PoseLibrary.juggled() if airborne else PoseLibrary.ko()
		FighterState.State.DASH:
			return PoseLibrary.dash()
		FighterState.State.SIDESTEP:
			var steps: int = _data.scroll.sidestep_frames if _data.scroll != null else 1
			return PoseLibrary.sidestep(state.sidestep_side, float(state.state_frame) / float(maxi(1, steps)))
		FighterState.State.TRANSFORM:
			return PoseLibrary.transforming()
		FighterState.State.DOWN:
			return PoseLibrary.lying()
		FighterState.State.ROLL:
			var total: int = _data.tech_roll_frames if state.roll_tech else _data.ground_roll_frames
			return PoseLibrary.roll(float(state.state_frame) / float(maxi(1, total)), state.roll_tech)
		FighterState.State.THROW:
			var throw: MoveData = _data.get_move(state.move)
			return PoseLibrary.throwing(throw, state) if throw != null else PoseLibrary.grabbing()
		FighterState.State.THROWN:
			return PoseLibrary.juggled() if _is_tossed(state) else PoseLibrary.hitstun()
		FighterState.State.WALL_SPLAT:
			return PoseLibrary.wall_splat()
		FighterState.State.WALL_STAGGER:
			return _stagger_pose(state)
		FighterState.State.GETUP:
			var t: float = float(state.state_frame) / float(maxi(1, _data.getup_frames))
			return PoseLibrary.blend(PoseLibrary.rising(), PoseLibrary.stance(), clampf(t, 0.0, 1.0))
	return PoseLibrary.stance()


## Feet first: spread-eagled against the wall. Side on: teetering on the leg
## away from the wall. Either way, limp once it topples.
func _stagger_pose(state: FighterState) -> Dictionary:
	var pose: Dictionary
	if state.wall_hit == FighterState.WALL_HIT_CRUMPLE:
		return PoseLibrary.wall_crumple(_crumple_t(state), CRUMPLE_PRESS_END)
	if state.wall_hit == FighterState.WALL_HIT_FEET:
		pose = PoseLibrary.wall_star(state.state_frame)
	else:
		# Yaw grows turning left, so the wall is on the left if it's a quarter
		# turn left of the facing.
		var wall_on_left: bool = FixedMath.yaw_delta(state.facing, state.wall_dir) > 0
		pose = PoseLibrary.one_leg_teeter(state.state_frame, wall_on_left)
	var falling: int = state.state_frame - state.stun_frames
	if state.pos.y <= 0 and falling >= 0:
		var t: float = float(falling) / float(maxi(1, _data.wall_fall_frames))
		pose = PoseLibrary.blend(pose, PoseLibrary.juggled(), clampf(t, 0.0, 1.0))
	return pose


func _is_bursting(state: FighterState) -> bool:
	return (_data != null and _data.burst != null and state.state == FighterState.State.ATTACK
			and _data.get_move(state.move) == _data.burst)


func _color_for(state: FighterState) -> Color:
	var form: int = _shown_form(state) if _data != null else FighterState.NO_FORM
	var base: Color = body_color
	if form >= 0 and form < form_colors.size():
		base = form_colors[form]
	if state.state == FighterState.State.TRANSFORM:
		# Pulses between the dark charge colour and the form (once revealed).
		var pulse: float = 0.5 + 0.5 * sin(state.state_frame * 0.5)
		return transform_color.lerp(base, pulse if form != FighterState.NO_FORM else pulse * 0.3)
	match state.state:
		FighterState.State.HITSTUN, FighterState.State.THROWN, FighterState.State.WALL_SPLAT, \
				FighterState.State.WALL_STAGGER:
			return hitstun_color
		FighterState.State.BLOCK:
			return block_color
		FighterState.State.BLOCKSTUN:
			return blockstun_color
		FighterState.State.KO:
			return ko_color
		FighterState.State.DASH, FighterState.State.SIDESTEP:
			return dash_color
		FighterState.State.DOWN:
			return down_color
		FighterState.State.ROLL:
			return tech_color if state.roll_tech else down_color
		FighterState.State.GETUP:
			return getup_color
	return base


## Turns the curled body over along the roll, from lying on its back: a
## sideways roll is a log roll, a backward one a backward roll, anything
## between a mix. Whole turns, so a ground roll ends on its back again; a
## tech roll comes up onto its feet over its last part. Driven by the sim's
## tick, smoothed between ticks.
func _show_roll() -> void:
	var frame: float = float(_roll_frame) - 1.0 + Engine.get_physics_interpolation_fraction()
	var t: float = clampf(frame / float(_roll_frames), 0.0, 1.0)
	var speed: float = float(_data.tech_roll_speed if _roll_tech else _data.ground_roll_speed)
	var distance: float = speed * float(_roll_frames) / 1000.0
	var turns: float = maxf(1.0, roundf(distance / (TAU * ROLL_RADIUS)))
	# The sim moves the roll at a constant speed, so it turns at a constant
	# rate too: rolling, not sliding then spinning.
	var spin: float = t
	var dir := Vector3(-sin(_roll_rel), 0.0, -cos(_roll_rel))
	var axis: Vector3 = Vector3.UP.cross(dir).normalized()
	var lying := Basis(Vector3.RIGHT, PI / 2.0)
	var angle: float = TAU * turns
	if _roll_tech:
		# Rolling back (or forward) comes over onto the feet: a quarter turn
		# less (more) than whole turns. Sideways, the rise below does it.
		angle -= PI / 2.0 * dir.dot(Vector3.BACK)
	var basis: Basis = Basis(axis, angle * spin) * lying
	# Curled up mid-roll: the centre rides higher, a little bounce each half
	# turn, and the body gathers over the feet instead of lying behind them.
	# Tucks in quickly and stays tucked for most of the roll.
	var tuck: float = clampf(minf(t, 1.0 - t) / 0.2, 0.0, 1.0)
	tuck = tuck * tuck * (3.0 - 2.0 * tuck)
	var bounce: float = 0.04 * absf(sin(angle * spin))
	var pos := Vector3(0.0, lerpf(LIE_HEIGHT, ROLL_RADIUS, tuck) + bounce * tuck, _body_rest.y * (1.0 - tuck))
	if _roll_tech and t > TECH_RISE_FROM:
		var u: float = (t - TECH_RISE_FROM) / (1.0 - TECH_RISE_FROM)
		u = u * u * (3.0 - 2.0 * u)
		basis = Basis(basis.get_rotation_quaternion().slerp(Quaternion.IDENTITY, u))
		pos = pos.lerp(_body_rest, u)
	_body.basis = basis
	_body.position = pos


func _process(delta: float) -> void:
	if _body == null:
		return  # Not set up yet.
	if _rolling:
		_show_roll()
	elif not _down:
		# Presentation only: easing the lean uses frame time, never the sim.
		_tilt = move_toward(_tilt, _tilt_target, TILT_SPEED * delta)
		# Tip over around a level axis turned by _tilt_yaw (no turning of the
		# body itself): _tilt_yaw 0 tips it straight back.
		_body.basis = Basis(Vector3.RIGHT.rotated(Vector3.UP, _tilt_yaw), _tilt)
		# Lying flat, the body rests on the fighter's feet height instead of
		# standing up from it.
		var flat: float = _tilt / (PI / 2.0)
		_body.position = Vector3(0.0, lerpf(_body_rest.y, LIE_HEIGHT, flat), 0.0)
	_pose = PoseLibrary.blend(_pose, _target_pose, 1.0 - exp(-POSE_SPEED * delta))
	_body.apply(_pose)
	var t: float = Engine.get_physics_interpolation_fraction()
	position = _prev_pos.lerp(_cur_pos, t)
	rotation.y = lerp_angle(_prev_yaw, _cur_yaw, t)
