class_name OpponentBot
extends RefCounted
## A CPU opponent. Toggled with F9 (Match).
##
## How it plays:
## - It sees the foe REACTION_TICKS late (about a human's reaction time) for
##   everything it reacts to: blocking an attack, punishing a whiff,
##   anti-airing a jump, noticing a sidestep. So it can't block a jab on
##   reaction any more than a person can; it has to read.
## - Far off, it closes in (walking, now and then dashing or jumping in).
## - In footsie range it keeps moving (stepping in and out, strafing) and
##   pokes at the edge of its reach, so its pokes can whiff and be punished.
## - Up close it mixes strings (P, P, P launcher), kicks, throws, sidesteps,
##   blocks and backs off.
## - When the foe walks or dashes in, it sometimes reads the attack: steps
##   to the side, holds block, or swings first. It sidesteps more against a
##   foe that jabs a lot.
## - It juggles after a launch, only going for an ender that will reach,
##   bursts at a random point in a combo, and picks a wake-up when knocked
##   down.
##
## Like AutoplayBot it only produces InputFrames, reading the sim state the
## way a player reads the screen. It is not part of the simulation: its
## random choices are just another source of input, like a human's.

const S := FighterState.State

## Ticks between something happening and the CPU acting on it.
const REACTION_TICKS: int = 14
## Distance it treats as safely in reach (milli-units, flat): this much less
## than the jab's full reach (step-in included).
const SAFE_MARGIN: int = 400
## How far past its jab's reach the footsie zone goes.
const FOOTSIE_DEPTH: int = 1000
const THROW_REACH: int = 950
const DASH_FROM: int = 2200
const JUMP_FROM: int = 1900
## Chance to block an attack it sees starting, and to break a throw.
const BLOCK_CHANCE: float = 0.35
const BREAK_CHANCE: float = 0.35
## Chance to punish an attack it sees whiff (still recovering, in reach).
const PUNISH_CHANCE: float = 0.6
## When the foe walks or dashes into reach (decided once each approach):
## chances to sidestep, hold block or swing first. A foe that jabs a lot
## gets sidestepped more.
const READ_SIDESTEP: float = 0.15
const READ_SIDESTEP_VS_JABBER: float = 0.35
const READ_BLOCK: float = 0.2
const READ_SWING: float = 0.3
## Jabs it must have seen in JAB_MEMORY ticks to treat the foe as a jabber.
const JABBER_JABS: int = 6
const JAB_MEMORY: int = 600
## Chance it throws behind itself, or to a side; otherwise forward.
const BACK_THROW_CHANCE: float = 0.35
const SIDE_THROW_CHANCE: float = 0.3
## How long it holds the foe before picking (ticks, random in this range).
const THROW_HOLD_MIN: int = 12
const THROW_HOLD_MAX: int = 40
## Chance, each tick a foe is seen falling in on it, to answer with punch + kick.
const ANTI_AIR_CHANCE: float = 0.05
## Chance to burst out of a combo, once a combo, after a random amount of
## damage in this range.
const BURST_CHANCE: float = 0.5
const BURST_DAMAGE_MIN: int = 90
const BURST_DAMAGE_MAX: int = 260
## Ticks between decisions (random in each range): in footsies, up close.
const FOOTSIE_THINK_MIN: int = 6
const FOOTSIE_THINK_MAX: int = 18
const CLOSE_THINK_MIN: int = 4
const CLOSE_THINK_MAX: int = 14

enum Plan { NONE, STRING, THROW, DASH_IN, JUMP_IN, MOVE, WAIT, BLOCK, SIDESTEP }

## Which fighter it plays.
var me: int = 1

var _rng := RandomNumberGenerator.new()
## Buttons held on the last tick (a button must be released to press again).
var _last: int = 0
var _plan: Plan = Plan.NONE
var _plan_ticks: int = 0
## Plan.MOVE / WAIT: walk at this yaw offset from the line to the foe (0 =
## toward), or stand, until _plan_ticks reaches _plan_length.
var _move_offset: int = 0
var _plan_length: int = 0
## Plan.DASH_IN: the button for the dash attack.
var _dash_button: int = InputFrame.BUTTON_PUNCH
## Strings: the moves to press in order, and how far along it is.
var _seq: Array[MoveData] = []
var _seq_i: int = 0
var _think: int = 20
## What it sees of the foe: the last REACTION_TICKS + 1 states, oldest first.
var _foe_seen: Array[FighterState] = []
## The last foe attack it saw start (in the delayed view), and how far in.
var _seen_move: int = FighterState.NO_MOVE
var _seen_frame: int = 0
## Ticks it saw the foe start a jab, within JAB_MEMORY.
var _foe_jabs: Array[int] = []
## Whether it has already decided about the foe's current approach.
var _read_rolled: bool = false
var _combo_burst: bool = false
var _burst_at: int = 0
var _was_in_combo: bool = false
var _wakeup: int = 0
var _break: bool = false
## The throw it's doing: where to throw (yaw from its facing) and when.
var _throw_offset: int = 0
var _throw_at: int = 0


func _init(p_me: int = 1, seed_value: int = 1) -> void:
	me = p_me
	_rng.seed = seed_value


func next_input(sim: CombatSim) -> InputFrame:
	var f: FighterState = sim.fighters[me]
	var foe: FighterState = sim.fighters[1 - me]
	var data: FighterData = sim.data_for(me)
	var to: Vector3i = foe.pos - f.pos
	var gap: int = int(Vector2(to.x, to.z).length())
	var toward: int = FixedMath.yaw_toward(to.x, to.z, f.facing)
	var seen: FighterState = _see(foe)
	_notice(sim, seen)

	# Taking a combo: maybe burst out once it hurts.
	var in_combo: bool = sim.is_in_combo(me)
	if in_combo and not _was_in_combo:
		_combo_burst = _rng.randf() < BURST_CHANCE
		_burst_at = _rng.randi_range(BURST_DAMAGE_MIN, BURST_DAMAGE_MAX)
	_was_in_combo = in_combo
	_plan_ticks += 1

	match f.state:
		S.DOWN:
			return _wakeup_input(sim, f, toward)
		S.THROWN:
			return _break_input(sim, f)
		S.THROW:
			return _throw_aim_input(f)
		S.HITSTUN, S.WALL_SPLAT, S.WALL_STAGGER:
			_reset_plan()
			if _combo_burst and f.combo_damage >= _burst_at and f.burst_available:
				return _press(InputFrame.BUTTON_SPECIAL | InputFrame.BUTTON_DASH)
			return _idle()
		S.BLOCKSTUN:
			return _hold(InputFrame.BUTTON_BLOCK, true, toward)
		S.KO, S.ROLL, S.GETUP, S.TRANSFORM:
			return _idle()
		S.SIDESTEP:
			_reset_plan()
			# Out of the step: punish an attack it sees missing.
			if (f.state_frame >= data.scroll.sidestep_frames and _whiffing(sim, seen, foe)
					and gap < _reach(data, data.neutral_punch)):
				return _press(InputFrame.BUTTON_PUNCH, true, toward)
			return _idle()
	_wakeup = -1
	_break = false

	# The foe is being comboed: keep it going.
	if sim.is_in_combo(1 - me) and foe.state != S.THROWN and _plan != Plan.STRING:
		return _combo_input(sim, f, foe, gap, toward)

	var free: bool = f.state == S.IDLE or f.state == S.WALK or f.state == S.BLOCK

	# The foe is seen jumping in: sometimes the scroll's punch + kick move beats it.
	if (free and seen.pos.y > 0 and seen.vel.y < 0 and (seen.state == S.AIR or seen.state == S.ATTACK)
			and gap < _reach(data, data.neutral_punch) and data.punch_kick_attack() != null
			and _rng.randf() < ANTI_AIR_CHANCE):
		_reset_plan()
		return _press(InputFrame.BUTTON_PUNCH | InputFrame.BUTTON_KICK, true, toward)

	# A foe attack seen starting: sometimes block it (late, like a person:
	# only slower moves get blocked this way). One seen whiffing in reach:
	# punish it.
	if seen.state == S.ATTACK and _plan != Plan.STRING and free:
		if seen.move != _seen_move or seen.state_frame < _seen_frame:
			_seen_move = seen.move
			if gap < _reach(data, data.neutral_kick) and _rng.randf() < BLOCK_CHANCE:
				_start_plan(Plan.BLOCK, 8)
		if (_plan != Plan.BLOCK and _whiffing(sim, seen, foe) and gap < _reach(data, data.neutral_punch) - 100
				and _rng.randf() < PUNISH_CHANCE):
			_start_launcher_string(data)
	_seen_frame = seen.state_frame if seen.state == S.ATTACK else 0

	if _plan == Plan.BLOCK:
		if foe.state == S.ATTACK or _plan_ticks < _plan_length:
			return _hold(InputFrame.BUTTON_BLOCK, true, toward)
		_reset_plan()
		_think = 0  # Act straight away.

	return _neutral_input(sim, f, foe, gap, toward)


# --- What it sees ---------------------------------------------------------------

## Records the foe's state this tick and returns the one it sees now:
## REACTION_TICKS old.
func _see(foe: FighterState) -> FighterState:
	_foe_seen.append(foe.clone())
	if _foe_seen.size() > REACTION_TICKS + 1:
		_foe_seen.pop_front()
	return _foe_seen[0]


## Keeps track of the foe's habits, from what it sees.
func _notice(sim: CombatSim, seen: FighterState) -> void:
	var foe_data: FighterData = sim.data_for(1 - me)
	if seen.state == S.ATTACK and seen.state_frame == 1 and seen.move == foe_data.move_id(foe_data.neutral_punch):
		_foe_jabs.append(sim.tick)
	while not _foe_jabs.is_empty() and sim.tick - _foe_jabs[0] > JAB_MEMORY:
		_foe_jabs.pop_front()


func _foe_jabs_a_lot() -> bool:
	return _foe_jabs.size() >= JABBER_JABS


## True if the foe was seen in the recovery of an attack that hasn't hit
## anything, and is still in that attack now.
func _whiffing(sim: CombatSim, seen: FighterState, foe: FighterState) -> bool:
	if seen.state != S.ATTACK or foe.state != S.ATTACK or seen.move != foe.move or seen.hit_mask != 0:
		return false
	var move: MoveData = sim.data_for(1 - me).get_move(seen.move)
	return move != null and seen.state_frame > move.startup + move.active


## How far (flat) `move` reaches from where the attacker stands: its step-in,
## hitbox and the foe's body.
func _reach(data: FighterData, move: MoveData) -> int:
	if move == null or move.hitbox == null:
		return 0
	return move.advance + move.hitbox.forward + move.hitbox.radius + data.hurtbox_radius


# --- Neutral -----------------------------------------------------------------

func _neutral_input(sim: CombatSim, f: FighterState, foe: FighterState, gap: int, toward: int) -> InputFrame:
	var data: FighterData = sim.data_for(me)
	var free: bool = f.state == S.IDLE or f.state == S.WALK or f.state == S.BLOCK
	var jab_reach: int = _reach(data, data.neutral_punch)
	var close: int = jab_reach - SAFE_MARGIN
	var deciding: bool = _plan == Plan.NONE or _plan == Plan.MOVE or _plan == Plan.WAIT
	if deciding:
		if not free:
			return _idle()
		# Read: the foe walks or dashes in toward reach, so it's about to
		# attack (decided once each time it comes in).
		if gap > jab_reach + FOOTSIE_DEPTH:
			_read_rolled = false
		elif not _read_rolled and gap < jab_reach + 300 and (foe.state == S.WALK or foe.state == S.DASH):
			_read_rolled = true
			var r: float = _rng.randf()
			var sidestep: float = READ_SIDESTEP_VS_JABBER if _foe_jabs_a_lot() else READ_SIDESTEP
			if r < sidestep and data.scroll != null:
				_start_plan(Plan.SIDESTEP)
			elif r < sidestep + READ_BLOCK:
				_start_plan(Plan.BLOCK, 20)
				return _hold(InputFrame.BUTTON_BLOCK, true, toward)
			elif r < sidestep + READ_BLOCK + READ_SWING:
				_start_string(data, [data.neutral_punch])
		_think -= 1
		if _plan == Plan.NONE or _plan == Plan.MOVE or _plan == Plan.WAIT:
			if gap > jab_reach + FOOTSIE_DEPTH:
				_far_decision(data, gap)
			elif _think <= 0:
				if gap > close:
					_footsie_decision(sim, data, gap, jab_reach)
				else:
					_close_decision(sim, data)

	match _plan:
		Plan.STRING:
			return _string_input(sim, f, toward)
		Plan.SIDESTEP:
			_reset_plan()
			return _sidestep()
		Plan.MOVE:
			if _plan_ticks >= _plan_length or (_move_offset == 0 and gap < close):
				_reset_plan()  # Done, or stepped in close enough.
				return _idle()
			return _walk(FixedMath.wrap_yaw(toward + _move_offset))
		Plan.WAIT:
			if _plan_ticks >= _plan_length:
				_reset_plan()
			return _idle()
		Plan.THROW:
			if _plan_ticks > 60:
				_reset_plan()
				return _idle()
			if gap > THROW_REACH:
				return _walk(toward)
			_reset_plan()
			return _press(data.throw_move.throw_input, true, toward)
		Plan.DASH_IN:
			if f.state == S.DASH:
				var scroll: ScrollData = data.scroll
				if f.state_frame <= scroll.dash_startup_frames:
					return _idle()  # A button now would make a sidestep.
				var attack: MoveData = scroll.dash_attack if _dash_button == InputFrame.BUTTON_PUNCH else scroll.dash_kick_attack
				var travel_ends: bool = f.state_frame >= scroll.dash_startup_frames + scroll.dash_frames - 1
				# Only once it will reach (or the dash is running out).
				if gap < _reach(data, attack) - 200 or travel_ends:
					_reset_plan()
					return _press(_dash_button, true, toward)
				return _idle()
			if _plan_ticks > 1:
				_reset_plan()
				return _idle()
			return _press(InputFrame.BUTTON_DASH, true, toward)
		Plan.JUMP_IN:
			if f.state == S.AIR:
				if gap < 1700 and f.vel.y <= 40:
					return _press(InputFrame.BUTTON_KICK, false, toward)
				return _idle()
			if _plan_ticks > 2:
				_reset_plan()
				return _idle()
			return _press(InputFrame.BUTTON_JUMP, true, toward)
	return _idle()


## Far off: close in, now and then by dashing or jumping in.
func _far_decision(data: FighterData, gap: int) -> void:
	if _think <= 0:
		_think = _rng.randi_range(FOOTSIE_THINK_MIN, FOOTSIE_THINK_MAX)
		var r: float = _rng.randf()
		if gap < DASH_FROM + 400 and gap > DASH_FROM - 400 and r < 0.25 and data.scroll != null:
			_dash_button = InputFrame.BUTTON_PUNCH if _rng.randf() < 0.7 else InputFrame.BUTTON_KICK
			_start_plan(Plan.DASH_IN)
			return
		if gap < JUMP_FROM + 300 and gap > JUMP_FROM - 300 and r < 0.4:
			_start_plan(Plan.JUMP_IN)
			return
	# Walk in, sometimes at an angle.
	if _plan != Plan.MOVE:
		_start_move(_rng.randi_range(-120, 120) if _rng.randf() < 0.4 else 0, _rng.randi_range(15, 40))


## Footsie range (just outside where it's sure to hit): keeps moving and
## pokes at the edge of its reach, so pokes can whiff.
func _footsie_decision(sim: CombatSim, data: FighterData, gap: int, jab_reach: int) -> void:
	_think = _rng.randi_range(FOOTSIE_THINK_MIN, FOOTSIE_THINK_MAX)
	var r: float = _rng.randf()
	if r < 0.25 and gap < jab_reach + 150:
		_start_string(data, [data.neutral_punch])  # Poke: may fall short.
	elif r < 0.4 and gap < _reach(data, data.neutral_kick):
		_start_string(data, [data.neutral_kick])
	elif r < 0.6:
		_start_move(0, _rng.randi_range(8, 20))  # Step in.
	elif r < 0.7:
		_start_move(FixedMath.YAW_HALF, _rng.randi_range(8, 18))  # Step back.
	elif r < 0.85:
		_start_move(FixedMath.YAW_QUARTER if _rng.randf() < 0.5 else -FixedMath.YAW_QUARTER,
				_rng.randi_range(10, 25))  # Strafe.
	elif r < 0.92 and gap > 1800 and data.scroll != null:
		_dash_button = InputFrame.BUTTON_PUNCH if _rng.randf() < 0.6 else InputFrame.BUTTON_KICK
		_start_plan(Plan.DASH_IN)
	else:
		_start_plan(Plan.WAIT, _rng.randi_range(6, 15))  # Watch a moment.


## Up close: strings, kicks, throws, a sidestep or block read, or backing off.
func _close_decision(sim: CombatSim, data: FighterData) -> void:
	_think = _rng.randi_range(CLOSE_THINK_MIN, CLOSE_THINK_MAX)
	var r: float = _rng.randf()
	var sidestep: float = 0.15 if _foe_jabs_a_lot() else 0.07
	if r < 0.35:
		_start_launcher_string(data)
	elif r < 0.45:
		_start_string(data, [data.neutral_kick])
	elif r < 0.6:
		_start_string(data, [data.neutral_punch])
	elif r < 0.72 and data.throw_move != null:
		_start_plan(Plan.THROW)
	elif r < 0.72 + sidestep and data.scroll != null:
		_start_plan(Plan.SIDESTEP)
	elif r < 0.9:
		_start_plan(Plan.BLOCK, _rng.randi_range(10, 25))
	else:
		_start_move(FixedMath.YAW_HALF, _rng.randi_range(10, 25))  # Back off.


## Presses each move of `_seq` in turn: the first from neutral, each next one
## while the one before is playing (the sim queues it for its chain frame).
func _string_input(sim: CombatSim, f: FighterState, toward: int) -> InputFrame:
	var data: FighterData = sim.data_for(me)
	if _seq_i >= _seq.size():
		if f.state != S.ATTACK or _plan_ticks > 120:
			_reset_plan()
		return _idle()
	var want: MoveData = _seq[_seq_i]
	var ready: bool
	if _seq_i == 0:
		ready = f.state == S.IDLE or f.state == S.WALK or f.state == S.BLOCK
	else:
		ready = f.state == S.ATTACK and f.move == data.move_id(_seq[_seq_i - 1])
	if _seq_i > 0 and f.state != S.ATTACK:
		_reset_plan()  # The string was cut short (hit, or it ended).
		return _idle()
	if not ready:
		return _idle()
	var b: int = _button_for(data, want)
	var input: InputFrame = _press(b, true, toward)
	if input.buttons != 0:
		_seq_i += 1
	return input


## The button that starts `move` (from neutral or as the next of a string).
func _button_for(data: FighterData, move: MoveData) -> int:
	if move == data.neutral_kick:
		return InputFrame.BUTTON_KICK
	for m: MoveData in data.moves:
		if m != null and m.next_on_kick == move:
			return InputFrame.BUTTON_KICK
	return InputFrame.BUTTON_PUNCH


# --- Offense on a comboed foe ----------------------------------------------------

## Juggling (or wall comboing): follows the foe and punches as it comes into
## reach. Usually stays on P, P (no ender) so the juggle carries on; with a
## few hits in, sometimes ends with the P, P, K hammer kick, but only while
## the foe is close enough for it to reach.
func _combo_input(sim: CombatSim, f: FighterState, foe: FighterState, gap: int, toward: int) -> InputFrame:
	var data: FighterData = sim.data_for(me)
	var jab: MoveData = data.neutral_punch
	var p2: MoveData = jab.next_on_punch
	var hammer: MoveData = p2.next_on_kick if p2 != null else null
	_reset_plan()
	var move: MoveData = data.get_move(f.move) if f.state == S.ATTACK else null
	var free: bool = f.state == S.IDLE or f.state == S.WALK or f.state == S.BLOCK
	if foe.state == S.DOWN:
		return _idle()
	if free and gap > _reach(data, jab) - SAFE_MARGIN - 200:
		return _walk(toward)
	if foe.pos.y > 1400 or (foe.vel.y > 0 and foe.state == S.HITSTUN):
		return _idle()  # Let it come back down into reach.
	var want: int = 0
	if move == null or move == jab:
		want = InputFrame.BUTTON_PUNCH
	elif move == p2 and foe.pos.y <= 0 and not foe.launched:
		want = InputFrame.BUTTON_PUNCH  # Standing hit: P, P, P launches.
	elif (move == p2 and hammer != null and foe.juggle_hits >= 5 and gap < _reach(data, hammer) - 700
			and _rng.randf() < 0.15):
		want = InputFrame.BUTTON_KICK  # P, P, K: the hammer kick ender, while it will reach.
	return _press(want, true, toward)


# --- Getting hit -----------------------------------------------------------------

## Knocked down: picks a wake-up once, then does it.
func _wakeup_input(sim: CombatSim, f: FighterState, toward: int) -> InputFrame:
	_reset_plan()
	if _wakeup < 0:
		_wakeup = _rng.randi_range(0, 4)
	var data: FighterData = sim.data_for(me)
	var side: int = FixedMath.wrap_yaw(toward + FixedMath.YAW_QUARTER)
	match _wakeup:
		0:  # Tech roll sideways if it can, else stand.
			if not f.hard_knockdown and f.state_frame < data.tech_window:
				return _press(InputFrame.BUTTON_DASH, true, side)
			return _hold(InputFrame.BUTTON_BLOCK)
		1:  # Stand up.
			return _hold(InputFrame.BUTTON_BLOCK)
		2:  # Get-up kick.
			return _press(InputFrame.BUTTON_KICK, true, toward)
		3:  # Roll back.
			return _walk(FixedMath.wrap_yaw(toward + FixedMath.YAW_HALF))
	return _idle()  # Stay down a while.


## Holding the foe in a throw: after a moment, picks a direction.
func _throw_aim_input(f: FighterState) -> InputFrame:
	if f.state_frame <= 1:
		var r: float = _rng.randf()
		if r < BACK_THROW_CHANCE:
			_throw_offset = FixedMath.YAW_HALF
		elif r < BACK_THROW_CHANCE + SIDE_THROW_CHANCE:
			_throw_offset = FixedMath.YAW_QUARTER * (1 if _rng.randf() < 0.5 else -1)
		else:
			_throw_offset = 0
		_throw_at = _rng.randi_range(THROW_HOLD_MIN, THROW_HOLD_MAX)
	if f.throw_release_frame > 0 or f.state_frame < _throw_at:
		return _idle()
	return _walk(FixedMath.wrap_yaw(f.throw_from + _throw_offset))


## Held in a throw: sometimes breaks it with the throw's own buttons.
func _break_input(sim: CombatSim, f: FighterState) -> InputFrame:
	_reset_plan()
	if f.state_frame <= 1:
		_break = _rng.randf() < BREAK_CHANCE
	if not _break or f.state_frame < 5 or f.held_by < 0:
		return _idle()
	var thrower: FighterState = sim.fighters[f.held_by]
	var throw: MoveData = sim.data_for(f.held_by).get_move(thrower.move)
	return _press(throw.throw_input if throw != null else 0)


# --- Helpers -------------------------------------------------------------------

## Starts `plan`; `length` is how long a MOVE / WAIT / BLOCK plan lasts.
func _start_plan(plan: Plan, length: int = 0) -> void:
	_plan = plan
	_plan_ticks = 0
	_plan_length = length


## Walk at `offset` from the line to the foe (0 toward, YAW_HALF away,
## ±YAW_QUARTER strafing) for `ticks`.
func _start_move(offset: int, ticks: int) -> void:
	_start_plan(Plan.MOVE, ticks)
	_move_offset = offset


func _start_launcher_string(data: FighterData) -> void:
	_start_string(data, [data.neutral_punch, data.neutral_punch.next_on_punch,
			data.neutral_punch.next_on_punch.next_on_punch])


func _start_string(data: FighterData, moves: Array) -> void:
	_seq.clear()
	for m: MoveData in moves:
		if m != null:
			_seq.append(m)
	_seq_i = 0
	_start_plan(Plan.STRING)


func _reset_plan() -> void:
	_plan = Plan.NONE
	_seq.clear()
	_seq_i = 0


## Presses `buttons` (only if they were released last tick; otherwise this
## tick releases them, so the next press registers).
func _press(buttons: int, moving: bool = false, dir: int = 0) -> InputFrame:
	var b: int = buttons if (_last & buttons) == 0 else 0
	_last = b
	return InputFrame.new(moving, dir, b)


func _hold(buttons: int, moving: bool = false, dir: int = 0) -> InputFrame:
	_last = buttons
	return InputFrame.new(moving, dir, buttons)


## A sidestep, left or right at random.
func _sidestep() -> InputFrame:
	var side: int = InputFrame.BUTTON_PUNCH if _rng.randf() < 0.5 else InputFrame.BUTTON_KICK
	_last = 0
	return _press(InputFrame.BUTTON_DASH | side)


func _walk(dir: int) -> InputFrame:
	_last = 0
	return InputFrame.new(true, dir, 0)


func _idle() -> InputFrame:
	_last = 0
	return InputFrame.new()
