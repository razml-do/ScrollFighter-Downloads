class_name AutoplayBot
extends RefCounted
## Debug only: plays player 1 by itself to show a combo, for recording and
## checking how juggles look. Started with a user argument, e.g.
##   Godot --path . -- --autoplay=mash      (launch, then mash punch)
##   Godot --path . -- --autoplay=string    (launch, then P, P, P strings)
##   Godot --path . -- --autoplay=kick      (launch, one string, kick ender)
##   Godot --path . -- --autoplay=dash      (dash launcher, then mash punch)
##   Godot --path . -- --autoplay=hammer    (launch, P, P, then the P, P, K hammer kick)
##   Godot --path . -- --autoplay=hammerstand (P, P, K on a standing dummy)
##   Godot --path . -- --autoplay=dashkick  (dash in, kick: the push kick)
##   Godot --path . -- --autoplay=dragon    (punch + kick on a standing dummy)
##   Godot --path . -- --autoplay=throw     (walk up and throw: forward, back, sides)
##   Godot --path . -- --autoplay=air       (jump-in kick, air bolt, air dash punch, ...)
## It only produces InputFrames, like a player would; it reads sim state the
## way a player reads the screen.

var style: String = "mash"
var _last: int = 0
var _strings: int = 0
var _throws: int = 0


func _init(p_style: String) -> void:
	style = p_style


## The style asked for on the command line, or "" if none.
static func requested_style() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--autoplay="):
			return arg.trim_prefix("--autoplay=")
	return ""


func next_input(sim: CombatSim) -> InputFrame:
	var a: FighterState = sim.fighters[0]
	var d: FighterState = sim.fighters[1]
	var data: FighterData = sim.data_for(0)
	var jab: MoveData = data.neutral_punch
	var p2: MoveData = jab.next_on_punch
	var move: MoveData = data.get_move(a.move) if a.state == FighterState.State.ATTACK else null
	var gap: int = absi(a.pos.z - d.pos.z) + absi(a.pos.x - d.pos.x)

	# Downed dummy: the wait for it to get up.
	if d.state == FighterState.State.DOWN or d.state == FighterState.State.ROLL or d.state == FighterState.State.GETUP:
		_strings = 0
		return InputFrame.new()
	if style == "throw":
		return _throw_input(a, d, data, gap)
	if style == "air":
		return _air_input(a, d, gap)
	# Walk up to the dummy, then open with P, P, P (or dash in and uppercut).
	var walk_to: int = 2200 if style == "dash" or style == "dashkick" else 1100
	if not d.launched and d.state != FighterState.State.HITSTUN and move == null 			and a.state != FighterState.State.DASH and gap > walk_to:
		return InputFrame.new(true, 0, 0)
	var want: int = 0
	if not d.launched and style == "dash":
		want = InputFrame.BUTTON_PUNCH if a.state == FighterState.State.DASH and a.state_frame > data.scroll.dash_startup_frames else (InputFrame.BUTTON_DASH if move == null else 0)
	elif not d.launched and style == "dashkick":
		want = InputFrame.BUTTON_KICK if a.state == FighterState.State.DASH and a.state_frame > data.scroll.dash_startup_frames else (InputFrame.BUTTON_DASH if move == null and a.state != FighterState.State.DASH else 0)
	elif not d.launched and style == "dragon":
		want = InputFrame.BUTTON_PUNCH | InputFrame.BUTTON_KICK if move == null else 0
	elif not d.launched:
		want = InputFrame.BUTTON_KICK if move == p2 and style == "hammerstand" else InputFrame.BUTTON_PUNCH
	elif d.pos.y > 0 and move == null and (d.vel.y > 0 or d.pos.y > 1400):
		want = 0  # Like a player: wait for it to come down into reach.
	elif d.pos.y > 0:
		match style:
			"dragon":
				want = 0
			"string":
				want = InputFrame.BUTTON_PUNCH if move == p2 or move == jab or move == null else 0
			"hammer":
				# One P, P string, then P, P, K.
				if move == null or move == jab:
					want = InputFrame.BUTTON_PUNCH
					if move == null:
						_strings += 1
				elif move == p2:
					want = InputFrame.BUTTON_KICK if _strings >= 2 else 0
			"kick":
				if move == null and _strings >= 1:
					want = InputFrame.BUTTON_KICK
				elif move == null or move == jab:
					want = InputFrame.BUTTON_PUNCH
					if move == null:
						_strings += 1
				elif move == p2:
					want = 0
			_:
				# Not during punch_2: plain P, P strings, no launcher ender.
				want = InputFrame.BUTTON_PUNCH if move != p2 else 0
	var b: int = want if _last == 0 else 0
	_last = b
	return InputFrame.new(false, 0, b)


## Walks up and throws, forward, back and to the sides in turn, once the dummy
## stands still. Picks the direction half a second into the hold.
func _throw_input(a: FighterState, d: FighterState, data: FighterData, gap: int) -> InputFrame:
	if a.state == FighterState.State.THROW and a.state_frame >= 30:
		var turn: int = [0, 512, 256, 768][(_throws - 1) % 4]
		return InputFrame.new(true, a.throw_from + turn, 0)
	var free: bool = a.state == FighterState.State.IDLE or a.state == FighterState.State.WALK
	if not free or d.state != FighterState.State.IDLE:
		_last = 0
		return InputFrame.new()
	if gap > 1100:
		return InputFrame.new(true, FixedMath.yaw_toward(d.pos.x - a.pos.x, d.pos.z - a.pos.z, a.facing), 0)
	var b: int = data.throw_move.throw_input if _last == 0 else 0
	if b != 0:
		_throws += 1
	_last = b
	return InputFrame.new(false, 0, b)


## Takes turns: a forward jump-in air kick; a jump straight up with the air
## bolt at the top; a jump, air dash in and air punch. Always aims at the
## dummy.
func _air_input(a: FighterState, d: FighterState, gap: int) -> InputFrame:
	var toward: int = FixedMath.yaw_toward(d.pos.x - a.pos.x, d.pos.z - a.pos.z, a.facing)
	var routine: int = _throws % 3
	var standing: bool = a.state == FighterState.State.IDLE or a.state == FighterState.State.WALK
	if standing:
		if d.state != FighterState.State.IDLE:
			return InputFrame.new()
		var start: int = [2300, 3000, 3800][routine]
		if gap > start:
			return InputFrame.new(true, toward, 0)
		if gap < start - 600:
			return InputFrame.new(true, FixedMath.wrap_yaw(toward + FixedMath.YAW_HALF), 0)  # Back off.
		_throws += 1
		_last = 0
		return InputFrame.new(routine == 0, toward, InputFrame.BUTTON_JUMP)
	if a.state == FighterState.State.AIR:
		routine = (_throws - 1) % 3
		var want: int = 0
		match routine:
			0:
				want = InputFrame.BUTTON_KICK if gap < 1700 else 0
			1:
				want = InputFrame.BUTTON_SPECIAL if a.vel.y <= 0 else 0
			2:
				want = InputFrame.BUTTON_DASH if a.vel.y <= 30 else 0
		var b: int = want if _last == 0 else 0
		_last = b
		return InputFrame.new(b != 0, toward, b)
	if a.state == FighterState.State.DASH and a.pos.y > 0 and gap < 1300:
		var b2: int = InputFrame.BUTTON_PUNCH if _last == 0 else 0
		_last = b2
		return InputFrame.new(false, toward, b2)
	_last = 0
	return InputFrame.new()
