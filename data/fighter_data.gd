class_name FighterData
extends Resource
## Stats for one fighter body. Distances in milli-units (1000 = 1 m),
## speeds in milli-units per tick, accelerations in milli-units per tick².
## Yaw is measured in steps (1024 per full turn).

@export var display_name: String = ""
@export var max_hp: int = 1000
@export var max_mana: int = 100

@export_group("Movement")
## 100 mm/tick = 6 m/s at 60 Hz.
@export var walk_speed: int = 100
## Upward speed at the start of a jump.
@export var jump_velocity: int = 150
@export var gravity: int = 9
## How quickly knockback speed bleeds off while grounded.
@export var ground_friction: int = 6
## Max yaw steps per tick when turning toward the move direction while
## walking. 512 or more = instant (any turn is at most half a circle).
@export_range(1, 1024) var turn_speed: int = 64

@export_group("Juggle")
## The height (milli-units, feet above the floor) juggle hits hold a target
## at: each air hit pops it up to this plus the move's juggle_lift, so it
## hovers there for as long as the hits keep coming.
@export var juggle_height: int = 900
## Gravity while stunned in the air (launched or juggled). Paired with a
## fast, high launch and strong juggle pops it gives snappy arcs rather than
## a slow float.
@export var juggle_gravity: int = 6
## Gravity once the target has taken a juggle hit. Same as juggle_gravity
## by default; raise it to make juggled targets drop sooner after the hits
## stop.
@export var juggle_fall_gravity: int = 6
## Every juggle hit knocks the target up at least this far (milli-units),
## so no hit feels dead, but never above juggle_ceiling.
@export var juggle_min_bump: int = 150
## Juggle pops never take the target's feet above this height (milli-units),
## so the next normal can still reach it. A target already there is held.
@export var juggle_ceiling: int = 1400
## How quickly knockback speed bleeds off while in the air. Together with
## each move's knockback_speed this sets how far a juggle hit carries the
## target, which is what ends juggles: the target drifts out of reach.
@export var air_friction: int = 2
## Each air hit already taken this combo adds this to the next juggle hit's
## push (milli-units per tick), so every hit carries the target further than
## the last until it's out of reach: that's what ends juggles. With a low
## air_friction the target soon drifts away faster than the attacker can
## walk after it, so chasing only buys a hit or two.
@export var juggle_push_growth: int = 12
## Safety cap: after this many air hits in one combo, hits stop holding the
## target up and it falls. Normal juggles end on distance long before this.
@export_range(1, 100) var max_juggle_hits: int = 15

@export_group("Wall")
## A juggled fighter carried into a wall always splats. Which part of the body
## meets it depends on the angle between the way its head points
## (juggle_yaw) and the wall (yaw steps, 256 = 90 degrees): within
## wall_head_angle of straight in, head first (sticks and slides down);
## more than wall_feet_angle off, feet first (star-stanced against the wall);
## in between, side on (teeters on one leg).
@export_range(0, 512) var wall_head_angle: int = 128
@export_range(0, 512) var wall_feet_angle: int = 384
## Side-on and feet-first impacts drop the fighter to the floor, where it
## stays up, helpless, for wall_stagger_frames ticks, then topples over away
## from the wall over wall_fall_frames ticks into a knockdown.
@export_range(1, 120) var wall_stagger_frames: int = 30
@export_range(1, 60) var wall_fall_frames: int = 14
## A staggering fighter hit straight into the wall (see wall_peel_angle)
## is shoved into it and crumples down it over this many ticks into a
## knockdown.
@export_range(1, 120) var wall_crumple_frames: int = 26
## Head first, the fighter carries on up the wall while a launch still lifts
## it, then sticks for wall_splat_hold_frames ticks before sliding down.
@export_range(0, 120) var wall_splat_hold_frames: int = 20
## A standing fighter knocked into a wall (MoveData.wall_splat) head first is
## thrown up it at this speed before it sticks, so it can be wall comboed.
@export var wall_stand_splat_rise: int = 80
## How fast a splatted fighter slides down the wall (milli-units/tick).
## Reaching the floor ends the wall combo in a knockdown.
@export var wall_slide_speed: int = 14
## A hit on a fighter on a wall (splatted or staggering) coming in at least
## this far (yaw steps, 256 = 90 degrees; 228 is about 80) from straight into
## the wall knocks it off into a new juggle along the wall. Closer to straight
## on, it stays pinned (splatted) or crumples (staggering).
@export_range(0, 512) var wall_peel_angle: int = 228

@export_group("Knockdown")
## A fighter landing from a juggle (or hit by a knockdown move) lies DOWN.
## In the first tech_window ticks after a normal landing, Special Movement
## (+ a direction) tech rolls: an invincible roll that ends standing.
@export_range(0, 60) var tech_window: int = 8
@export_range(1, 60) var tech_roll_frames: int = 28
@export var tech_roll_speed: int = 52
@export_range(0, 60) var tech_roll_invulnerable: int = 25
## Lying down: no input is read for the first down_min_frames ticks; after
## down_max_frames the fighter stands up by itself.
@export_range(0, 120) var down_min_frames: int = 12
@export_range(1, 300) var down_max_frames: int = 70
## Lying down, a direction rolls along the floor that way and stays down.
@export_range(1, 60) var ground_roll_frames: int = 28
@export var ground_roll_speed: int = 38
## Standing up (block, or by itself): getup_frames ticks, hittable by
## anything. Holding a direction while standing up steps that way.
@export_range(1, 60) var getup_frames: int = 14
@export var getup_step_speed: int = 40
## Punch / Kick in a jump: one air attack per jump (air_move moves). Must
## be in moves.
@export var air_punch: MoveData
@export var air_kick: MoveData
## The throw (see MoveData's throw group). Must be in moves.
@export var throw_move: MoveData
## Kick while lying down: rises with this attack. Must be in moves.
@export var getup_attack: MoveData

@export_group("Hurtbox")
## Vertical capsule standing on the fighter's feet.
@export var hurtbox_radius: int = 400
@export var hurtbox_height: int = 1800

@export_group("Moves")
## Every move this fighter can perform. A move's index in this list is its id
## in the sim state (a plain int, so the state stays rollback-friendly).
@export var moves: Array[MoveData] = []
## Moves started by pressing punch / kick from neutral.
@export var neutral_punch: MoveData
@export var neutral_kick: MoveData

## Combo burst: started from hitstun with Special Attack + Special Movement,
## once per round. Must also be in moves.
@export var burst: MoveData

@export_group("Scroll")
## The equipped scroll: Special Attack, Special Movement and the moves they add.
@export var scroll: ScrollData

@export_group("Exo-core")
## The forms this fighter can transform into: form 1 (the default), then
## form 2. At most MAX_EXO_FORMS. Empty = the Core button does nothing.
@export var exo_cores: Array[ExoCoreData] = []

const MAX_EXO_FORMS: int = 2


## Every move this fighter can perform: its own moves, then its scroll's,
## then each exo-core's abilities. A move's index in this list is its id in
## the sim state.
func all_moves() -> Array[MoveData]:
	var out: Array[MoveData] = moves.duplicate()
	if scroll != null:
		out.append_array(scroll.moves)
	for core: ExoCoreData in exo_cores:
		if core != null:
			out.append_array(core.abilities())
	return out


## The move with this id, or null (FighterState.NO_MOVE or out of range).
func get_move(id: int) -> MoveData:
	if id < 0:
		return null
	if id < moves.size():
		return moves[id]
	id -= moves.size()
	if scroll != null:
		if id < scroll.moves.size():
			return scroll.moves[id]
		id -= scroll.moves.size()
	for core: ExoCoreData in exo_cores:
		if core == null:
			continue
		var abilities: Array[MoveData] = core.abilities()
		if id < abilities.size():
			return abilities[id]
		id -= abilities.size()
	return null


func move_id(move: MoveData) -> int:
	return all_moves().find(move)


## The scroll's special attack, or null if there is none.
func special_attack() -> MoveData:
	return scroll.special_attack if scroll != null else null


## The scroll's Punch + Kick move, or null if there is none.
func punch_kick_attack() -> MoveData:
	return scroll.punch_kick_attack if scroll != null else null


## The exo-core for this form index, or null (FighterState.NO_FORM or out of range).
func exo_core(form: int) -> ExoCoreData:
	return exo_cores[form] if form >= 0 and form < exo_cores.size() else null


## The transformation frame from which the chosen form is locked in and shown.
## Form 1's, since until then the choice is hidden. 0 = no exo-cores.
func transform_reveal_frame() -> int:
	return exo_cores[0].reveal_frame if not exo_cores.is_empty() else 0


## How long transforming into `form` takes (its own transform_frames).
func transform_frames(form: int) -> int:
	var core: ExoCoreData = exo_core(form)
	return core.transform_frames if core != null else 0


## Problems with this data, if any (empty = valid).
func validate() -> PackedStringArray:
	var problems: PackedStringArray = []
	var every: Array[MoveData] = all_moves()
	# Only special moves (the scroll's and the exo-cores') deal chip damage.
	for move: MoveData in moves:
		if move != null and move.chip_damage != 0:
			problems.append("'%s' is a normal move but deals chip damage" % move.move_name)
	if throw_move != null and not throw_move.is_throw():
		problems.append("throw '%s' has no throw_input" % throw_move.move_name)
	if throw_move != null and throw_move.throw_hold_frames < throw_move.throw_break_window:
		problems.append("throw '%s' is released before its break window ends" % throw_move.move_name)
	for move: MoveData in [air_punch, air_kick] + ([scroll.air_special] if scroll != null else []):
		if move != null and not move.air_move:
			problems.append("air attack '%s' is not an air_move" % move.move_name)
	if scroll != null and scroll.air_special != null and not scroll.moves.has(scroll.air_special):
		problems.append("air special '%s' is not in the scroll's moves" % scroll.air_special.move_name)
	for move: MoveData in [neutral_punch, neutral_kick, burst, getup_attack, throw_move,
			air_punch, air_kick]:
		if move != null and not moves.has(move):
			problems.append("neutral move '%s' is not in moves" % move.move_name)
	if scroll != null and scroll.special_attack != null and not scroll.moves.has(scroll.special_attack):
		problems.append("special attack '%s' is not in the scroll's moves" % scroll.special_attack.move_name)
	if scroll != null and scroll.dash_attack != null and not scroll.moves.has(scroll.dash_attack):
		problems.append("dash attack '%s' is not in the scroll's moves" % scroll.dash_attack.move_name)
	if scroll != null and scroll.dash_kick_attack != null and not scroll.moves.has(scroll.dash_kick_attack):
		problems.append("dash kick '%s' is not in the scroll's moves" % scroll.dash_kick_attack.move_name)
	if punch_kick_attack() != null and not scroll.moves.has(punch_kick_attack()):
		problems.append("punch + kick move '%s' is not in the scroll's moves" % punch_kick_attack().move_name)
	if exo_cores.size() > MAX_EXO_FORMS:
		problems.append("more than %d exo-cores" % MAX_EXO_FORMS)
	for core: ExoCoreData in exo_cores:
		if core == null:
			problems.append("exo_cores contains an empty slot")
		elif core.reveal_frame > core.transform_frames:
			problems.append("exo-core '%s' reveals after its transformation ends" % core.display_name)
		elif core.abilities().size() != 2:
			problems.append("exo-core '%s' needs two abilities" % core.display_name)
	for move: MoveData in every:
		if move == null:
			problems.append("moves contains an empty slot")
			continue
		if move.hitbox == null and move.projectile == null:
			problems.append("'%s' has neither a hitbox nor a projectile" % move.move_name)
		for next: MoveData in [move.next_on_punch, move.next_on_kick]:
			if next != null and not every.has(next):
				problems.append("'%s' chains into '%s', which is not in moves" % [move.move_name, next.move_name])
		if move.has_chain() and (move.chain_frame > move.total_frames() + 1
				or move.chain_window_end < 1 or move.chain_window_end > move.total_frames()):
			problems.append("'%s' has a chain window outside its frames" % move.move_name)
		if move.is_rising() and move.last_air_frame() <= move.startup + move.active:
			problems.append("'%s' has landing recovery longer than its recovery" % move.move_name)
		if move.mana_cost > max_mana:
			problems.append("'%s' costs more mana than the bar holds" % move.move_name)
		if move.exo_cancel_window_end > move.total_frames():
			problems.append("'%s' has an exo cancel window outside its frames" % move.move_name)
		if move.special_cancel_window_end > 0 and (move.special_cancel_frame > move.total_frames() + 1
				or move.special_cancel_window_end > move.total_frames()):
			problems.append("'%s' has a special cancel window outside its frames" % move.move_name)
	return problems
