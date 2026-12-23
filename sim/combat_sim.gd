class_name CombatSim
extends RefCounted
## The deterministic fixed-timestep simulation. One call to step() is one
## 60 Hz tick. Reads only InputFrames and FighterData; never touches nodes,
## the camera, engine physics or delta time.

## The arena floor is a square from -ARENA_HALF_EXTENT to +ARENA_HALF_EXTENT
## on X and Z (milli-units).
const ARENA_HALF_EXTENT: int = 10000
## Ticks between a knockout and the next round starting (2 s).
const ROUND_END_DELAY: int = 120

var tick: int = 0
var fighters: Array[FighterState] = []
## Round number, starting at 1.
var round_number: int = 1
## Rounds won per fighter slot.
var wins: Array[int] = []
## Ticks left until the next round; 0 while a round is being fought.
var round_end_timer: int = 0
## Projectiles in flight, in the order they were fired.
var projectiles: Array[ProjectileState] = []
## Id given to the next projectile fired.
var next_projectile_id: int = 1
## Match rule: false = hits and chip deal no damage (training). Everything
## else (hitstun, launches, juggles, mana) works as usual.
var damage_enabled: bool = true

## Static setup per fighter slot. Shared, never modified, not part of the state.
var _data: Array[FighterData] = []
var _spawns: Array[Vector3i] = []
var _spawn_facings: Array[int] = []


## Adds a fighter and returns its slot index.
func add_fighter(data: FighterData, spawn: Vector3i, facing: int) -> int:
	_data.append(data)
	_spawns.append(spawn)
	_spawn_facings.append(FixedMath.wrap_yaw(facing))
	fighters.append(_fresh_fighter(fighters.size()))
	wins.append(0)
	return fighters.size() - 1


func data_for(index: int) -> FighterData:
	return _data[index]


## A throw's two buttons may be pressed up to this many ticks apart.
const THROW_PRESS_GAP: int = 3
## How far (yaw steps) the direction held into a throw must change to count as
## a new one; small changes are the camera moving.
const THROW_DIR_CHANGE: int = 96


## Advances one tick. inputs[i] is fighter i's input; a missing or null
## entry counts as no input.
func step(inputs: Array[InputFrame]) -> void:
	_update_projectiles()
	var frame_inputs: Array[InputFrame] = []
	for i: int in fighters.size():
		var input: InputFrame = inputs[i] if i < inputs.size() else null
		frame_inputs.append(input if input != null else InputFrame.new())
	# Before anyone moves, so a break treats both fighters the same.
	for i: int in fighters.size():
		_try_break_throw(i, frame_inputs[i])
	for i: int in fighters.size():
		_update_throw_aim(i, frame_inputs[i])
	for i: int in fighters.size():
		_update_fighter(i, frame_inputs[i])
	_resolve_hits()
	_update_round()
	tick += 1


func clone() -> CombatSim:
	var c := CombatSim.new()
	c.tick = tick
	for f: FighterState in fighters:
		c.fighters.append(f.clone())
	c.round_number = round_number
	c.wins = wins.duplicate()
	c.round_end_timer = round_end_timer
	for p: ProjectileState in projectiles:
		c.projectiles.append(p.clone())
	c.next_projectile_id = next_projectile_id
	c.damage_enabled = damage_enabled
	c._data = _data.duplicate()
	c._spawns = _spawns.duplicate()
	c._spawn_facings = _spawn_facings.duplicate()
	return c


## The whole state as ints, for comparing states and checksums.
func to_array() -> Array[int]:
	var out: Array[int] = [tick, round_number, round_end_timer, int(damage_enabled)]
	out.append_array(wins)
	for f: FighterState in fighters:
		out.append_array(f.to_array())
	out.append_array([next_projectile_id, projectiles.size()])
	for p: ProjectileState in projectiles:
		out.append_array(p.to_array())
	return out


func _fresh_fighter(index: int) -> FighterState:
	var f := FighterState.new()
	f.pos = _spawns[index]
	f.facing = _spawn_facings[index]
	f.hp = _data[index].max_hp
	f.mana = 0
	f.burst_available = true
	return f


## Starts the round-end countdown on a knockout (the last fighter standing
## wins the round; a double KO is a draw), then resets everyone.
func _update_round() -> void:
	if round_end_timer > 0:
		round_end_timer -= 1
		if round_end_timer == 0:
			_start_next_round()
		return
	var standing: Array[int] = []
	for i: int in fighters.size():
		if fighters[i].state != FighterState.State.KO:
			standing.append(i)
	if standing.size() == fighters.size():
		return
	if standing.size() == 1:
		wins[standing[0]] += 1
	round_end_timer = ROUND_END_DELAY


## Everyone back to their spawn with full HP and 0 mana, and no projectiles
## left in flight. Held buttons carry over, so a button held through the reset
## doesn't count as a new press.
func _start_next_round() -> void:
	round_number += 1
	projectiles.clear()
	for i: int in fighters.size():
		var held: int = fighters[i].prev_buttons
		fighters[i] = _fresh_fighter(i)
		fighters[i].prev_buttons = held


## Fighter `index`'s hurtbox this tick.
func hurtbox_of(index: int) -> Shapes.Capsule:
	var d: FighterData = _data[index]
	# Lying down it's a low body on the floor.
	var height: int = 2 * d.hurtbox_radius if is_downed(index) else d.hurtbox_height
	var f: FighterState = fighters[index]
	if f.state == FighterState.State.SIDESTEP and d.scroll != null and f.state_frame <= d.scroll.sidestep_frames:
		# Circling: the trailing side of the body is cut off (narrower, and
		# moved over so the leading edge stays where it was).
		var cut: int = d.scroll.sidestep_hurtbox_cut
		var radius: int = d.hurtbox_radius * (100 - cut) / 100
		var lead: int = FixedMath.wrap_yaw(f.facing + f.sidestep_side * FixedMath.YAW_QUARTER)
		var shift: int = d.hurtbox_radius - radius
		var center := Vector3i(f.pos.x + FixedMath.forward_x(lead, shift), f.pos.y, f.pos.z + FixedMath.forward_z(lead, shift))
		return Shapes.Capsule.new(center, radius, height)
	return Shapes.Capsule.new(f.pos, d.hurtbox_radius, height)


## Fighter `index`'s hitbox this tick, or null if it has no active hitbox.
## Valid after step(): it reflects the frame the fighter just played.
func active_hitbox_of(index: int) -> Shapes.Sphere:
	var f: FighterState = fighters[index]
	if f.state != FighterState.State.ATTACK:
		return null
	var move: MoveData = _data[index].get_move(f.move)
	if move == null or move.hitbox == null or not move.is_active_frame(f.state_frame):
		return null
	var hb: HitboxData = move.hitbox
	var offset := Vector3i(
			FixedMath.forward_x(f.facing, hb.forward),
			hb.up,
			FixedMath.forward_z(f.facing, hb.forward))
	return Shapes.Sphere.new(f.pos + offset, hb.radius)


## A projectile's hitbox.
func projectile_sphere(p: ProjectileState) -> Shapes.Sphere:
	return Shapes.Sphere.new(p.pos, _projectile_data(p).radius)


func _projectile_data(p: ProjectileState) -> ProjectileData:
	return _data[p.owner].get_move(p.move).projectile


## True if fighter `index` may start `move`: a move that fires a projectile
## can't be started while that fighter's last projectile is still out.
func can_start(index: int, move: MoveData) -> bool:
	if move.projectile == null:
		return true
	for p: ProjectileState in projectiles:
		if p.owner == index:
			return false
	return true


func _update_fighter(index: int, input: InputFrame) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var pressed: int = input.presses(f.prev_buttons)
	f.prev_buttons = input.buttons
	# Hitstop: frozen in place with every counter paused; presses wait.
	if f.hitstop > 0:
		f.hitstop -= 1
		f.buffered_presses |= pressed
		return
	pressed |= f.buffered_presses
	f.buffered_presses = 0

	var stunned: bool = (f.state == FighterState.State.HITSTUN or f.state == FighterState.State.WALL_SPLAT
			or f.state == FighterState.State.WALL_STAGGER)
	if stunned and f.burst_available and d.burst != null and input.is_burst(pressed):
		_start_burst(f, d)
	elif f.state == FighterState.State.ATTACK:
		_update_attack_transitions(index, input, pressed)
	if f.state == FighterState.State.DASH and f.pos.y <= 0 and f.state_frame >= d.scroll.dash_total_frames():
		_set_state(f, FighterState.State.IDLE)
	if f.state == FighterState.State.SIDESTEP and f.state_frame >= d.scroll.sidestep_total_frames():
		f.vel = Vector3i.ZERO
		_set_state(f, FighterState.State.IDLE)
	if f.state == FighterState.State.TRANSFORM and f.state_frame >= d.transform_frames(f.exo_choice):
		_finish_transform(f)
	if f.state == FighterState.State.DOWN and f.state_frame >= d.down_max_frames:
		_start_getup(f, d, input)  # Stood up by itself.
	if f.state == FighterState.State.ROLL and f.state_frame >= (d.tech_roll_frames if f.roll_tech else d.ground_roll_frames):
		f.vel = Vector3i.ZERO
		if f.roll_tech:
			_set_state(f, FighterState.State.IDLE)
		else:
			# Still down, but free to act again straight away.
			_set_state(f, FighterState.State.DOWN)
			f.state_frame = d.down_min_frames
	if f.state == FighterState.State.THROW:
		var throw: MoveData = d.get_move(f.move)
		if f.throw_toss_frame > 0 and f.state_frame >= _throw_landing_frame(f, throw) + throw.throw_recovery:
			f.move = FighterState.NO_MOVE
			_set_state(f, FighterState.State.IDLE)
	var stagger_ends: int = (d.wall_crumple_frames if f.wall_hit == FighterState.WALL_HIT_CRUMPLE
			else f.stun_frames + d.wall_fall_frames)
	if f.state == FighterState.State.WALL_STAGGER and f.state_frame >= stagger_ends and f.pos.y <= 0:
		# Toppled or crumpled down away from the wall: lies with its feet to it.
		f.facing = f.wall_dir
		_knock_down(f, false)
	if f.state == FighterState.State.GETUP and f.state_frame >= d.getup_frames:
		f.vel = Vector3i.ZERO
		_set_state(f, FighterState.State.IDLE)
	# Hitstun lasts stun_frames ticks after the hit, and an airborne fighter
	# stays stunned until it lands.
	if f.state == FighterState.State.HITSTUN and f.state_frame >= f.stun_frames and f.pos.y <= 0:
		f.knockback_speed = 0
		f.wall_splats = false
		f.launched = false
		f.juggle_hits = 0
		f.hover_frames = 0
		f.hard_knockdown = false
		_set_state(f, FighterState.State.IDLE)
	# Blockstun works the same way (always on the ground). If block is still
	# held, the grounded update below puts the fighter straight back in BLOCK.
	if f.state == FighterState.State.BLOCKSTUN and f.state_frame >= f.stun_frames:
		f.knockback_speed = 0
		_set_state(f, FighterState.State.IDLE)

	match f.state:
		FighterState.State.IDLE, FighterState.State.WALK, FighterState.State.BLOCK:
			_update_grounded(index, input, pressed)
		FighterState.State.DASH:
			_update_dash(index, input, pressed)
		FighterState.State.SIDESTEP:
			_update_sidestep(index, input, pressed)
		FighterState.State.TRANSFORM:
			_update_transform(index, pressed)
		FighterState.State.DOWN:
			_update_down(index, input, pressed)
		FighterState.State.ROLL:
			_update_roll(f, d)
		FighterState.State.GETUP:
			pass  # Keeps the step velocity it started with.
		FighterState.State.THROW:
			_update_throwing(f)
		FighterState.State.THROWN:
			_update_thrown(index)
		FighterState.State.AIR:
			_update_air(index, input, pressed)
		FighterState.State.ATTACK:
			_update_air_move(f, d)  # Ground moves: facing locked, moved only by step-in (below).
		FighterState.State.HITSTUN, FighterState.State.BLOCKSTUN, FighterState.State.KO:
			_update_stunned(f, d)  # A KO'd fighter slides and falls, then stays down.
		FighterState.State.WALL_SPLAT:
			_update_wall_splat(f, d)
		FighterState.State.WALL_STAGGER:
			_update_wall_stagger(f, d)

	# After the state update, so a move started this tick steps on its frame 1.
	if f.state == FighterState.State.ATTACK:
		_update_tracking(index)
		_update_advance(index)

	f.pos += f.vel
	var wall: int = _wall_reached(f.pos)
	f.pos.x = clampi(f.pos.x, -ARENA_HALF_EXTENT, ARENA_HALF_EXTENT)
	f.pos.z = clampi(f.pos.z, -ARENA_HALF_EXTENT, ARENA_HALF_EXTENT)
	# Any juggled fighter driven into a wall splats, even one launched while
	# already against it; not one slammed down out of a juggle.
	# A standing one only if the hit that pushed it was a wall_splat move.
	if (wall >= 0 and f.state == FighterState.State.HITSTUN and not f.hard_knockdown
			and (f.pos.y > 0 or (f.wall_splats and f.vel.y <= 0))):
		_wall_impact(f, d, wall)
	_resolve_floor(f)
	f.state_frame += 1
	_hold_rising_move(f)
	if not is_in_combo(index):
		f.combo_hits = 0
		f.combo_damage = 0
		f.combo_opened = FighterState.OPENED_NORMAL
	_spawn_projectile(index)
	_drain_exo_mana(f, d)


## Starts an exo ability, punch, kick or the special attack if one was
## pressed this tick. Returns true if a move started.
func _try_attack(index: int, input: InputFrame, pressed: int) -> bool:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	if _try_exo_ability(index, input, pressed):
		return true
	if _try_throw(index, input, pressed):
		return true
	if input.is_punch_kick(pressed) and d.punch_kick_attack() != null:
		_start_move(f, d.move_id(d.punch_kick_attack()), input)
		return true
	if (pressed & InputFrame.BUTTON_PUNCH) != 0 and d.neutral_punch != null:
		_start_move(f, d.move_id(d.neutral_punch), input)
		return true
	if (pressed & InputFrame.BUTTON_KICK) != 0 and d.neutral_kick != null:
		_start_move(f, d.move_id(d.neutral_kick), input)
		return true
	var special: MoveData = d.special_attack()
	if (pressed & InputFrame.BUTTON_SPECIAL) != 0 and special != null and can_start(index, special):
		_start_move(f, d.move_id(special), input)
		return true
	return false


func _update_grounded(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	if (pressed & InputFrame.BUTTON_CORE) != 0 and f.exo_form == FighterState.NO_FORM and not d.exo_cores.is_empty():
		_start_transform(f)
		return
	# Special Movement with Punch / Kick on the same tick: a sidestep.
	var side: int = _sidestep_side(pressed)
	if (pressed & InputFrame.BUTTON_DASH) != 0 and side != 0 and d.scroll != null:
		_start_sidestep(index, side)
		return
	if _try_attack(index, input, pressed):
		return
	if (pressed & InputFrame.BUTTON_DASH) != 0 and d.scroll != null:
		# Dash the held way, or straight ahead; facing snaps to it. It waits
		# dash_startup_frames before travelling (see _update_dash).
		if input.moving:
			f.facing = input.move_dir
		var moving: bool = d.scroll.dash_startup_frames == 0
		f.vel.x = FixedMath.forward_x(f.facing, d.scroll.dash_speed) if moving else 0
		f.vel.z = FixedMath.forward_z(f.facing, d.scroll.dash_speed) if moving else 0
		_set_state(f, FighterState.State.DASH)
		return
	# Guard while block is held: rooted, but blocking is aimed by hand: a held
	# direction turns the guard to face it at once (to block a crossup, hold
	# toward the attacker). Facing stays locked in blockstun. Attacks above
	# can still be pressed out of it.
	if input.is_held(InputFrame.BUTTON_BLOCK):
		if input.moving:
			f.facing = input.move_dir
		f.vel.x = 0
		f.vel.z = 0
		_set_state(f, FighterState.State.BLOCK)
		return

	if input.moving:
		# Move in the input direction at once; facing catches up at turn_speed.
		f.facing = FixedMath.turn_toward(f.facing, input.move_dir, d.turn_speed)
		f.vel.x = FixedMath.forward_x(input.move_dir, d.walk_speed)
		f.vel.z = FixedMath.forward_z(input.move_dir, d.walk_speed)
		_set_state(f, FighterState.State.WALK)
	else:
		f.vel.x = 0
		f.vel.z = 0
		_set_state(f, FighterState.State.IDLE)

	if (pressed & InputFrame.BUTTON_JUMP) != 0:
		# Horizontal velocity is kept for the whole jump (no air steering).
		f.vel.y = d.jump_velocity
		_set_state(f, FighterState.State.AIR)


## Starts the exo-core ability pressed this tick (Core + Special Attack /
## Special Movement) if the fighter is transformed, has the mana and the move
## can start. Spends its mana_cost. Returns true if it started.
func _try_exo_ability(index: int, input: InputFrame, pressed: int) -> bool:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var core: ExoCoreData = d.exo_core(f.exo_form)
	if core == null:
		return false
	var move: MoveData = core.ability_for(pressed)
	if move == null or f.mana < move.mana_cost or not can_start(index, move):
		return false
	f.mana -= move.mana_cost
	_start_move(f, d.move_id(move), input)
	return true


## Tapping Core in neutral: rooted for the transformation, which costs time
## but no mana. Picks form 1 unless Special Movement changes it.
func _start_transform(f: FighterState) -> void:
	f.vel = Vector3i.ZERO
	f.exo_choice = 0
	_set_state(f, FighterState.State.TRANSFORM)


## Until the reveal frame, each Special Movement press switches the chosen
## form between form 1 and form 2 (if the fighter has one).
func _update_transform(index: int, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var frame: int = f.state_frame + 1  # The frame about to play.
	var switch: int = InputFrame.BUTTON_DASH | InputFrame.PRESS_EXO_2  # Special Movement, Core held or not.
	if (pressed & switch) != 0 and frame < d.transform_reveal_frame() and d.exo_cores.size() > 1:
		f.exo_choice = 1 - f.exo_choice


func _finish_transform(f: FighterState) -> void:
	f.exo_form = f.exo_choice
	f.exo_choice = FighterState.NO_FORM
	f.exo_frames = 0
	_set_state(f, FighterState.State.IDLE)


## While transformed: one mana lost every mana_drain_interval ticks.
func _drain_exo_mana(f: FighterState, d: FighterData) -> void:
	var core: ExoCoreData = d.exo_core(f.exo_form)
	if core == null or f.state == FighterState.State.KO:
		return
	f.exo_frames += 1
	if core.mana_drain_interval > 0 and f.exo_frames % core.mana_drain_interval == 0:
		f.mana = maxi(0, f.mana - 1)


## `amount` of damage scaled by the target's form (transformed fighters take
## more); none at all while damage is switched off.
func _damage_taken(target_index: int, amount: int) -> int:
	return _scaled_damage(target_index, amount) if damage_enabled else 0


func _scaled_damage(target_index: int, amount: int) -> int:
	var core: ExoCoreData = _data[target_index].exo_core(fighters[target_index].exo_form)
	return amount if core == null else amount * core.damage_taken_percent / 100


## Tags the combo `target_index` is about to take by what the hit (or grab)
## caught it doing, if this is its first hit: an attack's startup is a
## counter, the recovery of an attack or a sidestep a punish.
func _tag_combo_opener(target_index: int) -> void:
	var f: FighterState = fighters[target_index]
	if f.combo_hits > 0 or is_in_combo(target_index):
		return
	f.combo_opened = FighterState.OPENED_NORMAL
	if f.state == FighterState.State.ATTACK:
		var move: MoveData = _data[target_index].get_move(f.move)
		if move == null:
			return
		if f.state_frame <= move.startup:
			f.combo_opened = FighterState.OPENED_COUNTER
		elif f.state_frame > move.startup + move.active:
			f.combo_opened = FighterState.OPENED_PUNISH
	elif f.state == FighterState.State.SIDESTEP and f.state_frame > _data[target_index].scroll.sidestep_frames:
		f.combo_opened = FighterState.OPENED_PUNISH


## Counts a hit (or a throw landing) towards the combo the target is taking.
func _count_combo_hit(target_index: int, amount: int) -> void:
	var f: FighterState = fighters[target_index]
	f.combo_hits += 1
	f.combo_damage += _scaled_damage(target_index, amount)


## A fighter in one of these states is still taking a combo: hit again, it
## counts as the same combo.
func is_in_combo(index: int) -> bool:
	match fighters[index].state:
		FighterState.State.HITSTUN, FighterState.State.KO, FighterState.State.DOWN, FighterState.State.THROWN, \
				FighterState.State.WALL_SPLAT, FighterState.State.WALL_STAGGER:
			return true
	return false


# --- Walls ------------------------------------------------------------------
# The arena's edges are walls. A juggled fighter carried into one always
# splats, one of three ways depending on which part of its body meets the
# wall (see _wall_impact):
# - Head first: it sticks there (WALL_SPLAT), back to the wall, sliding slowly
#   down, and lands in a knockdown. Hits keep it pinned (launchers too: they
#   don't launch it), except a wall_bound move (bounces it back off the
#   wall), a knockdown move (slams it down) and hits from far enough to the
#   side (peel it off along the wall). Either way the juggle carries on exactly
#   as before: juggle_hits keeps counting, so the carry keeps growing.
# - Side on, or feet first: it drops to the floor and staggers there
#   (WALL_STAGGER), then topples away from the wall into a knockdown. Hits on
#   it are ordinary hits.

## Yaw pointing into each wall.
const WALL_POS_X: int = 768
const WALL_NEG_X: int = 256
const WALL_POS_Z: int = 512
const WALL_NEG_Z: int = 0


## The wall (its yaw) a move to `after` (before clamping) pushed into, or -1:
## arriving at it, or pushing further into one it's already against. Moving
## along a wall doesn't count. In a corner, the wall it went further past.
func _wall_reached(after: Vector3i) -> int:
	var best: int = -1
	var best_over: int = 0
	var e: int = ARENA_HALF_EXTENT
	var candidates: Array[Vector2i] = [  # (overshoot, wall)
		Vector2i(after.x - e, WALL_POS_X),
		Vector2i(-e - after.x, WALL_NEG_X),
		Vector2i(after.z - e, WALL_POS_Z),
		Vector2i(-e - after.z, WALL_NEG_Z),
	]
	for c: Vector2i in candidates:
		if c.x > best_over:
			best_over = c.x
			best = c.y
	return best


## A juggled fighter has just arrived at `wall`: which part of it hit, from
## the way its head points, and the splat or stagger that follows.
func _wall_impact(f: FighterState, d: FighterData, wall: int) -> void:
	var off: int = absi(FixedMath.yaw_delta(wall, f.juggle_yaw))
	if off < d.wall_head_angle:
		f.wall_hit = FighterState.WALL_HIT_HEAD
	elif off > d.wall_feet_angle:
		f.wall_hit = FighterState.WALL_HIT_FEET
	else:
		f.wall_hit = FighterState.WALL_HIT_SIDE
	f.state_frame = 0
	f.wall_dir = wall
	# Knocked into it standing: thrown up it a little, so it sticks off the floor.
	var rising: int = maxi(0, f.vel.y) if f.pos.y > 0 else d.wall_stand_splat_rise
	f.wall_splats = false
	f.vel = Vector3i.ZERO
	f.knockback_speed = 0
	f.hover_frames = 0
	f.stun_frames = d.wall_stagger_frames
	match f.wall_hit:
		FighterState.WALL_HIT_HEAD:
			f.state = FighterState.State.WALL_SPLAT
			f.facing = FixedMath.wrap_yaw(wall + FixedMath.YAW_HALF)  # Back to the wall.
			# Still rising (launched right by the wall): carries on up it.
			f.vel.y = rising
			f.stun_frames = d.wall_splat_hold_frames
		FighterState.WALL_HIT_FEET:
			f.state = FighterState.State.WALL_STAGGER
			f.facing = wall  # Front to the wall, spread against it.
		_:
			# Side to the wall, facing along it: whichever way along it is
			# nearer to where it was facing.
			f.state = FighterState.State.WALL_STAGGER
			var a: int = FixedMath.wrap_yaw(wall + FixedMath.YAW_QUARTER)
			var b: int = FixedMath.wrap_yaw(wall - FixedMath.YAW_QUARTER)
			var to_a: int = absi(FixedMath.yaw_delta(f.facing, a))
			f.facing = a if to_a <= absi(FixedMath.yaw_delta(f.facing, b)) else b


## Splatted head first: rises on up the wall while the launch still carries
## it, then sticks there for wall_splat_hold_frames ticks (stun_frames is the
## tick the hold ends, pushed back while it rises), then slides down.
func _update_wall_splat(f: FighterState, d: FighterData) -> void:
	if f.vel.y > 0:
		f.vel.y = maxi(0, f.vel.y - (d.juggle_fall_gravity if f.juggle_hits > 0 else d.juggle_gravity))
		f.stun_frames = f.state_frame + 1 + d.wall_splat_hold_frames
	elif f.state_frame < f.stun_frames:
		f.vel.y = 0
	else:
		f.vel.y = -d.wall_slide_speed


## Staggering by a wall: drops straight down to the floor if still in the
## air, then stays up for wall_stagger_frames ticks from landing (stun_frames
## is pushed back while it falls), then topples (see _update_fighter).
func _update_wall_stagger(f: FighterState, d: FighterData) -> void:
	f.vel.x = 0
	f.vel.z = 0
	if f.pos.y > 0:
		f.vel.y -= d.juggle_fall_gravity
		f.stun_frames = f.state_frame + 1 + d.wall_stagger_frames
	else:
		f.vel.y = 0


## A hit on a fighter splatted on a wall that keeps it pinned there: not a
## wall ender, not a knockdown, and coming in close to straight into the wall.
func _pins_to_wall(target_index: int, hit: PendingHit) -> bool:
	var target: FighterState = fighters[target_index]
	var on_wall: bool = target.state == FighterState.State.WALL_SPLAT or target.state == FighterState.State.WALL_STAGGER
	if not on_wall or hit.move.wall_bound or hit.move.knockdown:
		return false
	return absi(FixedMath.yaw_delta(target.wall_dir, hit.dir)) < _data[target_index].wall_peel_angle


## Dash: travels at dash_speed for dash_frames ticks, then stands still for
## the recovery, during which an attack can be started. Punch at any point
## cancels it into the scroll's dash attack, if it has one.
func _update_dash(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var scroll: ScrollData = d.scroll
	if f.pos.y > 0:
		_update_air_dash(index, input, pressed)
		return
	var frame: int = f.state_frame + 1  # The frame about to play.
	if frame <= scroll.dash_startup_frames:
		# Still in the startup: Punch / Kick now turns it into a sidestep.
		var side: int = _sidestep_side(pressed)
		if side != 0:
			_start_sidestep(index, side)
			return
		f.vel.x = 0
		f.vel.z = 0
		return
	if (pressed & InputFrame.BUTTON_PUNCH) != 0 and scroll.dash_attack != null:
		_start_move(f, d.move_id(scroll.dash_attack), input)
		return
	if (pressed & InputFrame.BUTTON_KICK) != 0 and scroll.dash_kick_attack != null:
		_start_move(f, d.move_id(scroll.dash_kick_attack), input)
		return
	if frame <= scroll.dash_startup_frames + scroll.dash_frames:
		f.vel.x = FixedMath.forward_x(f.facing, scroll.dash_speed)
		f.vel.z = FixedMath.forward_z(f.facing, scroll.dash_speed)
		return
	f.vel.x = 0
	f.vel.z = 0
	_try_attack(index, input, pressed)


## Which sidestep a Punch / Kick press asks for (with Special Movement):
## Punch steps left, Kick right; 0 if neither was pressed.
func _sidestep_side(pressed: int) -> int:
	if (pressed & InputFrame.BUTTON_PUNCH) != 0:
		return FighterState.SIDESTEP_LEFT
	if (pressed & InputFrame.BUTTON_KICK) != 0:
		return FighterState.SIDESTEP_RIGHT
	return 0


func _start_sidestep(index: int, side: int) -> void:
	var f: FighterState = fighters[index]
	f.move = FighterState.NO_MOVE
	f.queued_move = FighterState.NO_MOVE
	f.vel = Vector3i.ZERO
	f.sidestep_side = side
	f.facing = _yaw_to_opponent(index, f.facing)
	f.state = FighterState.State.SIDESTEP
	f.state_frame = 0


## Sidestep: circles the nearest opponent at the distance it started from
## (re-measured every tick, so it follows a moving opponent), facing it, for
## sidestep_frames ticks; then stands for the recovery, during which an
## attack can be started.
func _update_sidestep(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var scroll: ScrollData = _data[index].scroll
	f.facing = _yaw_to_opponent(index, f.facing)
	var frame: int = f.state_frame + 1  # The frame about to play.
	if frame > scroll.sidestep_frames:
		f.vel.x = 0
		f.vel.z = 0
		_try_attack(index, input, pressed)
		return
	var side_yaw: int = FixedMath.wrap_yaw(f.facing + f.sidestep_side * FixedMath.YAW_QUARTER)
	var step := Vector3i(FixedMath.forward_x(side_yaw, scroll.sidestep_speed), 0,
			FixedMath.forward_z(side_yaw, scroll.sidestep_speed))
	var o: int = _opponent_of(index)
	f.vel = step
	if o < 0:
		return
	# Step along the tangent, then back out (or in) to the same radius.
	var centre: Vector3i = fighters[o].pos
	var rx: int = f.pos.x - centre.x
	var rz: int = f.pos.z - centre.z
	var radius: int = FixedMath.isqrt(rx * rx + rz * rz)
	var nx: int = rx + step.x
	var nz: int = rz + step.z
	var n: int = FixedMath.isqrt(nx * nx + nz * nz)
	if radius > 0 and n > 0:
		f.vel.x = centre.x + nx * radius / n - f.pos.x
		f.vel.z = centre.z + nz * radius / n - f.pos.z
	# Facing the opponent from where this step ends.
	f.facing = FixedMath.yaw_toward(centre.x - f.pos.x - f.vel.x, centre.z - f.pos.z - f.vel.z, f.facing)


## Tracking: during its startup a move turns toward the nearest opponent by
## up to its `tracking` per frame.
func _update_tracking(index: int) -> void:
	var f: FighterState = fighters[index]
	var move: MoveData = _data[index].get_move(f.move)
	if move == null or move.tracking <= 0 or move.is_throw() or f.state_frame + 1 > move.startup:
		return
	f.facing = FixedMath.turn_toward(f.facing, _yaw_to_opponent(index, f.facing), move.tracking)


## Knocked flat (landed from a juggle, or a knockdown hit): lies DOWN,
## still sliding from the knockback. The juggle is over.
func _knock_down(f: FighterState, hard: bool) -> void:
	f.vel.y = 0
	f.launched = false
	f.juggle_hits = 0
	f.hover_frames = 0
	f.hard_knockdown = hard
	f.ground_rolled = false
	f.state = FighterState.State.DOWN
	f.state_frame = 0


## Lying down. Right after a normal landing, Special Movement tech rolls
## (the held way, or back). Once down_min_frames have passed: kick = get-up
## attack, block = stand up (stepping the held way), a direction alone =
## roll along the floor. Otherwise it stays down (until down_max_frames).
func _update_down(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	f.vel.x = FixedMath.forward_x(f.knockback_dir, f.knockback_speed)
	f.vel.z = FixedMath.forward_z(f.knockback_dir, f.knockback_speed)
	f.knockback_speed = maxi(0, f.knockback_speed - d.ground_friction)
	var frame: int = f.state_frame + 1  # The frame about to play.
	if not f.hard_knockdown and frame <= d.tech_window and (pressed & InputFrame.BUTTON_DASH) != 0:
		var back: int = FixedMath.wrap_yaw(f.facing + FixedMath.YAW_HALF)
		_start_roll(f, input.move_dir if input.moving else back, true)
		return
	if frame <= d.down_min_frames:
		return
	if (pressed & InputFrame.BUTTON_KICK) != 0 and d.getup_attack != null:
		f.knockback_speed = 0
		_start_move(f, d.move_id(d.getup_attack), input)
	elif input.is_held(InputFrame.BUTTON_BLOCK) or (input.moving and f.ground_rolled):
		# Block stands up; so does a direction once it has already rolled
		# (one ground roll per knockdown, so holding a direction can't roll
		# forever).
		_start_getup(f, d, input)
	elif input.moving:
		f.ground_rolled = true
		_start_roll(f, input.move_dir, false)


func _start_roll(f: FighterState, dir: int, tech: bool) -> void:
	f.knockback_speed = 0
	f.hard_knockdown = false
	f.roll_dir = dir
	f.roll_tech = tech
	f.state = FighterState.State.ROLL
	f.state_frame = 0


func _update_roll(f: FighterState, d: FighterData) -> void:
	var speed: int = d.tech_roll_speed if f.roll_tech else d.ground_roll_speed
	f.vel.x = FixedMath.forward_x(f.roll_dir, speed)
	f.vel.z = FixedMath.forward_z(f.roll_dir, speed)


## Stands up over getup_frames ticks, stepping the held way if any. Can be
## hit by anything while rising.
func _start_getup(f: FighterState, d: FighterData, input: InputFrame) -> void:
	f.knockback_speed = 0
	f.hard_knockdown = false
	f.vel = Vector3i.ZERO
	if input.moving:
		f.vel.x = FixedMath.forward_x(input.move_dir, d.getup_step_speed)
		f.vel.z = FixedMath.forward_z(input.move_dir, d.getup_step_speed)
	f.state = FighterState.State.GETUP
	f.state_frame = 0


## True if fighter `index` is lying down or rolling on the floor: only
## hits_downed moves can hit it.
func is_downed(index: int) -> bool:
	var s: FighterState.State = fighters[index].state
	return s == FighterState.State.DOWN or s == FighterState.State.ROLL


## Runs at the start of an ATTACK tick: remembers a string or special-cancel
## press, starts the queued move on its chain frame, or ends the move once all
## its frames played (a 20-frame move hands control back on frame 21).
func _update_attack_transitions(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var move: MoveData = d.get_move(f.move)
	if move == null:
		_end_move(f)
		return
	var frame: int = f.state_frame + 1  # The frame about to play.
	# Punch and kick a tick apart still make the scroll's punch + kick move: the neutral
	# punch / kick started by the first press turns into it.
	if (frame <= 2 and d.punch_kick_attack() != null and (move == d.neutral_punch or move == d.neutral_kick)
			and input.is_punch_kick(pressed)):
		_start_move(f, d.move_id(d.punch_kick_attack()), input)
		return
	# Punch / Kick, then Special Movement within dash_startup_frames: the
	# punch / kick turns into a sidestep (left / right).
	if (d.scroll != null and frame <= d.scroll.dash_startup_frames and (pressed & InputFrame.BUTTON_DASH) != 0
			and (move == d.neutral_punch or move == d.neutral_kick)):
		_start_sidestep(index, FighterState.SIDESTEP_LEFT if move == d.neutral_punch else FighterState.SIDESTEP_RIGHT)
		return
	# The same for throws, with a little more time between the buttons.
	if (frame <= THROW_PRESS_GAP + 1 and (move == d.neutral_punch or move == d.neutral_kick or move == d.special_attack())
			and _try_throw(index, input, pressed)):
		return
	# Exo cancel: straight away, once this move has hit or been blocked.
	if f.hit_mask != 0 and frame <= move.exo_cancel_window_end and _try_exo_ability(index, input, pressed):
		return
	if f.queued_move == FighterState.NO_MOVE and frame <= move.chain_window_end:
		var next: MoveData = move.chain_for(pressed)
		if next != null:
			f.queued_move = d.move_id(next)
	var special: MoveData = d.special_attack()
	var special_id: int = d.move_id(special) if special != null else FighterState.NO_MOVE
	if (f.queued_move == FighterState.NO_MOVE and frame <= move.special_cancel_window_end
			and (pressed & InputFrame.BUTTON_SPECIAL) != 0 and special != null
			and can_start(index, special)):
		f.queued_move = special_id
	var start_frame: int = move.special_cancel_frame if f.queued_move == special_id else move.chain_frame
	if f.queued_move != FighterState.NO_MOVE and frame >= start_frame:
		_start_move(f, f.queued_move, input)
	elif frame > move.total_frames():
		_end_move(f)


## Step-in during a move's startup (MoveData.advance), along the locked
## facing. Stops short of any fighter in front whose body it would overlap.
func _update_advance(index: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var move: MoveData = d.get_move(f.move)
	if move != null and move.air_move:
		return  # Air moves keep their own motion (_update_air_move).
	f.vel.x = 0
	f.vel.z = 0
	if move == null:
		return
	var step: int = move.advance_on_frame(f.state_frame + 1)
	if move.is_rising() and (f.pos.y > 0 or f.vel.y > 0):
		step = move.rise_forward
	while step > 0 and _step_blocked(index, step):
		step = maxi(0, step - 10)
	f.vel.x = FixedMath.forward_x(f.facing, step)
	f.vel.z = FixedMath.forward_z(f.facing, step)


## True if stepping fighter `index` forward by `step` would bring its body
## into another standing fighter's in front of it (horizontally, where their
## heights overlap).
func _step_blocked(index: int, step: int) -> bool:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	var after := Vector3i(f.pos.x + FixedMath.forward_x(f.facing, step), f.pos.y,
			f.pos.z + FixedMath.forward_z(f.facing, step))
	for t: int in fighters.size():
		var other: FighterState = fighters[t]
		if t == index or other.state == FighterState.State.KO:
			continue
		if absi(other.pos.y - f.pos.y) >= maxi(d.hurtbox_height, _data[t].hurtbox_height):
			continue
		var to_x: int = other.pos.x - f.pos.x
		var to_z: int = other.pos.z - f.pos.z
		var ahead: int = -FixedMath.sin_q(f.facing) * to_x - FixedMath.cos_q(f.facing) * to_z
		if ahead <= 0:
			continue  # Behind or beside: never blocks the step.
		var gap: int = d.hurtbox_radius + _data[t].hurtbox_radius
		var dx: int = other.pos.x - after.x
		var dz: int = other.pos.z - after.z
		if dx * dx + dz * dz < gap * gap:
			return true
	return false


## Breaks out of a combo: spends the round's burst and starts the burst move
## where the fighter is, on the ground or in the air (it hangs in place until
## the move ends, then falls).
func _start_burst(f: FighterState, d: FighterData) -> void:
	f.burst_available = false
	f.launched = false
	f.knockback_speed = 0
	f.stun_frames = 0
	f.vel = Vector3i.ZERO
	f.move = d.move_id(d.burst)
	f.queued_move = FighterState.NO_MOVE
	f.hit_mask = 0
	f.state = FighterState.State.ATTACK
	f.state_frame = 0


## True if fighter `index` can't be hit this tick (an invulnerable move frame).
func is_invulnerable(index: int) -> bool:
	var f: FighterState = fighters[index]
	if f.state == FighterState.State.ROLL:
		return f.roll_tech and f.state_frame <= _data[index].tech_roll_invulnerable
	if f.state == FighterState.State.THROW or f.state == FighterState.State.THROWN:
		return true  # A throw in progress can't be interrupted.
	if f.state != FighterState.State.ATTACK:
		return false
	var move: MoveData = _data[index].get_move(f.move)
	return move != null and f.state_frame <= move.invulnerable_frames


func _end_move(f: FighterState) -> void:
	f.move = FighterState.NO_MOVE
	f.queued_move = FighterState.NO_MOVE
	# A move that ended in the air (the burst) falls from there.
	_set_state(f, FighterState.State.AIR if f.pos.y > 0 else FighterState.State.IDLE)


## Hitstun or blockstun: can't act. Slides along the knockback direction,
## slowing by ground_friction each tick, and falls (under the lighter
## juggle_gravity) if it was hit in the air.
func _update_stunned(f: FighterState, d: FighterData) -> void:
	f.vel.x = FixedMath.forward_x(f.knockback_dir, f.knockback_speed)
	f.vel.z = FixedMath.forward_z(f.knockback_dir, f.knockback_speed)
	var friction: int = d.air_friction if f.pos.y > 0 else d.ground_friction
	f.knockback_speed = maxi(0, f.knockback_speed - friction)
	if f.hover_frames > 0 and f.vel.y <= 0 and f.pos.y > 0:
		f.hover_frames -= 1  # At the top of a juggle pop: hang there.
		f.vel.y = 0
	elif f.pos.y > 0 or f.vel.y > 0:
		f.vel.y -= d.juggle_fall_gravity if f.juggle_hits > 0 else d.juggle_gravity


## Starts a grounded move, from neutral or as the next part of a string.
## Holding a direction aims it (facing snaps to it); the fighter stops and its
## facing stays locked until the move ends.
func _start_move(f: FighterState, move_id: int, input: InputFrame) -> void:
	if input.moving:
		f.facing = input.move_dir
	f.vel = Vector3i.ZERO
	f.move = move_id
	f.queued_move = FighterState.NO_MOVE
	f.hit_mask = 0
	# Always restart the frame count, even when chaining from another move.
	f.state = FighterState.State.ATTACK
	f.state_frame = 0


## Moves every projectile forward one tick and removes those that ran out
## of lifetime or left the arena. Runs before the fighters move.
func _update_projectiles() -> void:
	var kept: Array[ProjectileState] = []
	for p: ProjectileState in projectiles:
		var pd: ProjectileData = _projectile_data(p)
		p.pos.x += FixedMath.forward_x(p.facing, pd.speed)
		p.pos.z += FixedMath.forward_z(p.facing, pd.speed)
		p.pos.y -= pd.drop
		p.age += 1
		var limit: int = ARENA_HALF_EXTENT + pd.radius
		if p.age <= pd.lifetime and absi(p.pos.x) <= limit and absi(p.pos.z) <= limit and p.pos.y >= 0:
			kept.append(p)
	projectiles = kept


## Fires the current move's projectile on its first active frame.
func _spawn_projectile(index: int) -> void:
	var f: FighterState = fighters[index]
	if f.state != FighterState.State.ATTACK:
		return
	var move: MoveData = _data[index].get_move(f.move)
	if move == null or move.projectile == null or f.state_frame != move.projectile_frame():
		return
	var pd: ProjectileData = move.projectile
	var p := ProjectileState.new()
	p.id = next_projectile_id
	next_projectile_id += 1
	p.owner = index
	p.move = f.move
	p.facing = f.facing
	p.pos = f.pos + Vector3i(FixedMath.forward_x(f.facing, pd.forward), pd.up,
			FixedMath.forward_z(f.facing, pd.forward))
	projectiles.append(p)


## One hit or block found this tick, captured before any is applied.
class PendingHit:
	var attacker: int
	var target: int
	var blocked: bool
	var move: MoveData
	## Knockback direction: the attacker's facing, or the projectile's travel.
	var dir: int
	## Melee hits mark the attacker's hit_mask; projectiles vanish instead.
	var melee: bool

	func _init(p_attacker: int, p_target: int, p_blocked: bool, p_move: MoveData, p_dir: int,
			p_melee: bool) -> void:
		attacker = p_attacker
		target = p_target
		blocked = p_blocked
		move = p_move
		dir = p_dir
		melee = p_melee


## Checks every active hitbox and projectile against every other fighter's
## hurtbox, using positions after everyone has moved this tick. All hits are
## found first and applied after, so two fighters who hit each other on the
## same tick trade.
func _resolve_hits() -> void:
	# The move and whether it was blocked are captured now: applying one hit
	# changes the target's state, and in a trade that target's own hit still
	# has to be applied as it was when the hitboxes touched.
	var hits: Array[PendingHit] = []
	var grabs: Array[Vector2i] = []  # (thrower, target)
	for a: int in fighters.size():
		var hitbox: Shapes.Sphere = active_hitbox_of(a)
		if hitbox == null:
			continue
		if _data[a].get_move(fighters[a].move).is_throw():
			for t: int in fighters.size():
				if t != a and can_be_grabbed(t) and Shapes.sphere_hits_capsule(hitbox, hurtbox_of(t)):
					grabs.append(Vector2i(a, t))
					break
			continue
		for t: int in fighters.size():
			if t == a or (fighters[a].hit_mask & (1 << t)) != 0:
				continue
			if fighters[t].state == FighterState.State.KO or is_invulnerable(t):
				continue  # Can't be hit once knocked out, or while invulnerable.
			var move: MoveData = _data[a].get_move(fighters[a].move)
			if is_downed(t) and not move.hits_downed:
				continue  # Passes over a fighter lying on the floor.
			if Shapes.sphere_hits_capsule(hitbox, hurtbox_of(t)):
				var dir: int = fighters[a].facing
				if move.knockback_away:
					var away: Vector3i = fighters[t].pos - fighters[a].pos
					dir = FixedMath.yaw_toward(away.x, away.z, fighters[a].facing)
				hits.append(PendingHit.new(a, t, _is_guarding_against(t, fighters[a].pos), move, dir, true))
	hits.append_array(_resolve_projectiles())
	for hit: PendingHit in hits:
		if hit.blocked:
			_apply_block(hit)
		else:
			_apply_hit(hit)
	_apply_grabs(grabs)


## Projectiles of different fighters that touch cancel each other out. A
## projectile that touches a fighter other than its owner hits (or is
## blocked) and vanishes. Returns those hits, to be applied with the rest.
func _resolve_projectiles() -> Array[PendingHit]:
	var gone: Array[bool] = []
	gone.resize(projectiles.size())
	gone.fill(false)
	for i: int in projectiles.size():
		for j: int in range(i + 1, projectiles.size()):
			if gone[i] or gone[j] or projectiles[i].owner == projectiles[j].owner:
				continue
			if Shapes.spheres_touch(projectile_sphere(projectiles[i]), projectile_sphere(projectiles[j])):
				gone[i] = true
				gone[j] = true

	var hits: Array[PendingHit] = []
	for i: int in projectiles.size():
		if gone[i]:
			continue
		var p: ProjectileState = projectiles[i]
		var sphere: Shapes.Sphere = projectile_sphere(p)
		for t: int in fighters.size():
			if t == p.owner or fighters[t].state == FighterState.State.KO or is_invulnerable(t):
				continue
			if is_downed(t) and not _data[p.owner].get_move(p.move).hits_downed:
				continue
			if Shapes.sphere_hits_capsule(sphere, hurtbox_of(t)):
				hits.append(PendingHit.new(p.owner, t, _is_guarding_against(t, p.pos),
						_data[p.owner].get_move(p.move), p.facing, false))
				gone[i] = true
				break

	var kept: Array[ProjectileState] = []
	for i: int in projectiles.size():
		if not gone[i]:
			kept.append(projectiles[i])
	projectiles = kept
	return hits


## True if `target` is guarding (holding block or in blockstun) and the hit
## comes from a point (`from`) in front of it: the front half, split by the
## plane through the target's position facing sideways. Exactly side-on is
## not covered, so getting beside or behind a guard opens it up.
func _is_guarding_against(target_index: int, from: Vector3i) -> bool:
	var target: FighterState = fighters[target_index]
	if target.state != FighterState.State.BLOCK and target.state != FighterState.State.BLOCKSTUN:
		return false
	var to_attacker: Vector3i = from - target.pos
	var front_x: int = -FixedMath.sin_q(target.facing)
	var front_z: int = -FixedMath.cos_q(target.facing)
	return front_x * to_attacker.x + front_z * to_attacker.z > 0


func _apply_block(hit: PendingHit) -> void:
	var attacker: FighterState = fighters[hit.attacker]
	var target: FighterState = fighters[hit.target]
	var move: MoveData = hit.move

	if hit.melee:
		attacker.hit_mask |= 1 << hit.target
		attacker.hitstop = maxi(attacker.hitstop, move.block_hitstop)
	target.hitstop = maxi(target.hitstop, move.block_hitstop)
	attacker.mana = mini(attacker.mana + move.mana_on_block, _data[hit.attacker].max_mana)

	# Chip damage never kills: it can't take the last point of HP.
	target.hp = maxi(target.hp - _damage_taken(hit.target, move.chip_damage), mini(target.hp, 1))
	target.stun_frames = move.blockstun
	target.knockback_dir = hit.dir
	target.knockback_speed = move.block_pushback_speed
	target.vel.x = 0
	target.vel.z = 0
	# Frame 0 is the tick the block happened; frames 1..stun_frames follow.
	target.state = FighterState.State.BLOCKSTUN
	target.state_frame = 0


## Horizontal speed a juggle hit gives the target: the move's juggle_push,
## plus juggle_push_growth for every air hit already taken this combo, so
## juggles drift out of reach. A fixed_juggle_push move (the push kicks) always
## carries it the same distance, so it can't be used for long wall carries.
func _juggle_push_speed(move: MoveData, target: FighterState, target_data: FighterData) -> int:
	if move.fixed_juggle_push:
		return move.juggle_push
	return move.juggle_push + target.juggle_hits * target_data.juggle_push_growth


func _apply_hit(hit: PendingHit) -> void:
	var attacker: FighterState = fighters[hit.attacker]
	var target: FighterState = fighters[hit.target]
	var attacker_data: FighterData = _data[hit.attacker]
	var move: MoveData = hit.move
	var was_juggled: bool = ((target.state == FighterState.State.HITSTUN or target.state == FighterState.State.KO)
			and target.pos.y > 0)
	var on_wall: bool = target.state == FighterState.State.WALL_SPLAT or target.state == FighterState.State.WALL_STAGGER
	var wall_timer: int = target.stun_frames

	if hit.melee:
		attacker.hit_mask |= 1 << hit.target
		attacker.hitstop = maxi(attacker.hitstop, move.hitstop)
	target.hitstop = maxi(target.hitstop, move.hitstop)
	attacker.mana = mini(attacker.mana + move.mana_on_hit, attacker_data.max_mana)

	_tag_combo_opener(hit.target)
	target.hp = maxi(0, target.hp - _damage_taken(hit.target, move.damage))
	_count_combo_hit(hit.target, move.damage)
	target.move = FighterState.NO_MOVE
	target.exo_choice = FighterState.NO_FORM  # A hit cancels a transformation.
	target.queued_move = FighterState.NO_MOVE
	target.stun_frames = move.hitstun
	target.knockback_dir = hit.dir
	target.wall_splats = move.wall_splat and target.pos.y <= 0
	if target.pos.y > 0:
		target.knockback_speed = _juggle_push_speed(move, target, _data[hit.target])
	else:
		target.knockback_speed = move.knockback_speed
	target.vel.x = 0
	target.vel.z = 0
	# Knocked off a wall into a new juggle: pops up even from the floor.
	var off_wall: bool = false
	if on_wall and target.hp > 0:
		if _pins_to_wall(hit.target, hit):
			# Kept against the wall; the hit still counts towards the carry of
			# the juggle that follows.
			target.knockback_speed = 0
			target.juggle_hits += 1
			if target.state == FighterState.State.WALL_SPLAT:
				# Stuck there still: whatever is left of the hold, then sliding.
				target.stun_frames = maxi(0, wall_timer - target.state_frame)
				target.state_frame = 0
			elif target.wall_hit != FighterState.WALL_HIT_CRUMPLE:
				# Staggering: shoved into the wall, it crumples down it. Further
				# hits while it crumples don't restart it.
				target.wall_hit = FighterState.WALL_HIT_CRUMPLE
				target.state_frame = 0
			return
		# Bounced back off it, slammed down, or knocked off along it. All carry
		# on as a normal juggle hit.
		if move.wall_bound:
			target.knockback_dir = FixedMath.wrap_yaw(target.wall_dir + FixedMath.YAW_HALF)
		elif not move.knockdown:
			# Knocked off: flies along the wall the way the hit pushes, not
			# into it (or it would splat again straight away).
			var along: int = FixedMath.YAW_QUARTER if FixedMath.yaw_delta(target.wall_dir, hit.dir) > 0 else -FixedMath.YAW_QUARTER
			target.knockback_dir = FixedMath.wrap_yaw(target.wall_dir + along)
		off_wall = not move.knockdown
		if off_wall:
			target.knockback_speed = _juggle_push_speed(move, target, _data[hit.target])
	if not was_juggled:
		# A new juggle (or knocked off a wall) always tips the body straight
		# back from where it was facing, wherever the hit came from: head
		# behind, feet in front. Later juggle hits push it about without
		# turning it.
		target.juggle_yaw = FixedMath.wrap_yaw(target.facing + FixedMath.YAW_HALF)
	if is_downed(hit.target) or (move.knockdown and target.pos.y <= 0):
		# Hit while lying down, or knocked flat standing: (stays) down, no tech.
		if target.hp == 0:
			target.state = FighterState.State.KO
			target.state_frame = 0
		else:
			_knock_down(target, true)
		return
	if move.knockdown and target.pos.y > 0:
		# Slammed down out of a juggle: lands in a hard knockdown.
		target.vel.y = -move.spike_velocity
		target.hard_knockdown = true
		target.hover_frames = 0
		target.juggle_hits += 1
	# Launch only a grounded fighter, once per combo, so juggles can't loop.
	elif move.launch_velocity > 0 and target.pos.y <= 0 and not target.launched:
		target.vel.y = move.launch_velocity
		target.launched = true
	elif target.pos.y > 0 or off_wall:
		# A juggle hit knocks the target up to juggle_height + juggle_lift (the
		# speed that peaks exactly there under juggle_fall_gravity: v^2 = 2*g*h),
		# then it falls back down until the next hit catches it. Wherever it
		# was caught, the next pop goes back to the same height, so it never
		# sinks while the hits keep coming. A pop is at least juggle_min_bump,
		# but never goes above juggle_ceiling (out of reach); a target already
		# up there is held. juggle_hover hangs it at the top a moment. Past
		# max_juggle_hits it just falls. Knocked off a wall, it always pops.
		var td: FighterData = _data[hit.target]
		if off_wall or (move.juggle_lift > 0 and target.juggle_hits < td.max_juggle_hits):
			var apex: int = maxi(td.juggle_height + move.juggle_lift, target.pos.y + td.juggle_min_bump)
			var rise: int = mini(apex, td.juggle_ceiling) - target.pos.y
			target.vel.y = FixedMath.isqrt(2 * td.juggle_fall_gravity * rise) if rise > 0 else 0
			target.hover_frames = move.juggle_hover
		target.juggle_hits += 1
	# Always restart the state, even if already in hitstun (a re-hit).
	# Frame 0 is the tick the hit landed; frames 1..stun_frames follow.
	target.state = FighterState.State.KO if target.hp == 0 else FighterState.State.HITSTUN
	target.state_frame = 0


func _resolve_floor(f: FighterState) -> void:
	if f.pos.y > 0:
		return
	f.pos.y = 0
	f.air_used = 0
	var landed: bool = f.vel.y < 0
	if landed:
		f.vel.y = 0
	var air_attack: bool = f.state == FighterState.State.ATTACK and _move_of(f) != null and _move_of(f).air_move
	if f.state == FighterState.State.AIR or air_attack:
		# Landing ends a jump, and cuts an air attack short.
		f.move = FighterState.NO_MOVE
		f.queued_move = FighterState.NO_MOVE
		f.vel = Vector3i.ZERO
		_set_state(f, FighterState.State.IDLE)
	elif landed and f.state == FighterState.State.ATTACK and _move_of(f) != null and _move_of(f).is_rising():
		f.state_frame = _move_of(f).last_air_frame()  # Its landing recovery starts.
	elif f.state == FighterState.State.WALL_SPLAT and f.vel.y <= 0:
		_knock_down(f, false)  # Slid down the wall to the floor.
	elif f.state == FighterState.State.HITSTUN and (f.launched or f.juggle_hits > 0 or f.hard_knockdown):
		_knock_down(f, f.hard_knockdown)  # A juggle ends flat on the floor.


func _set_state(f: FighterState, new_state: FighterState.State) -> void:
	if f.state != new_state:
		f.state = new_state
		f.state_frame = 0


## Starts the throw if its buttons were pressed together. Returns true if it
## started.
func _try_throw(index: int, input: InputFrame, pressed: int) -> bool:
	var d: FighterData = _data[index]
	var throw: MoveData = d.throw_move
	if throw == null or not input.is_combo(pressed, throw.throw_input):
		return false
	var aim: InputFrame = input
	if _holding_away(index, input):
		# Backing off: still reaches for the opponent in front, not behind.
		aim = InputFrame.new(true, input.move_dir + FixedMath.YAW_HALF, input.buttons)
	var f: FighterState = fighters[index]
	_start_move(f, d.move_id(throw), aim)
	f.throw_carried_dir = input.move_dir if input.moving else -1
	f.throw_release_frame = 0
	return true


## True if the held direction points more than a quarter turn away from the
## nearest opponent.
func _holding_away(index: int, input: InputFrame) -> bool:
	if not input.moving:
		return false
	var toward: int = _yaw_to_opponent(index, fighters[index].facing)
	return absi(FixedMath.yaw_delta(toward, input.move_dir)) > FixedMath.YAW_QUARTER


## The nearest other fighter (flat distance), or -1 if there is none.
func _opponent_of(index: int) -> int:
	var best: int = -1
	var best_dist: int = 0
	for i: int in fighters.size():
		if i == index:
			continue
		var dx: int = fighters[i].pos.x - fighters[index].pos.x
		var dz: int = fighters[i].pos.z - fighters[index].pos.z
		var dist: int = dx * dx + dz * dz
		if best < 0 or dist < best_dist:
			best = i
			best_dist = dist
	return best


## Yaw from fighter `index` toward its nearest opponent (`fallback` if
## there is none or they stand on the same spot).
func _yaw_to_opponent(index: int, fallback: int) -> int:
	var o: int = _opponent_of(index)
	if o < 0:
		return fallback
	var to: Vector3i = fighters[o].pos - fighters[index].pos
	return FixedMath.yaw_toward(to.x, to.z, fallback)


## True if fighter `index` can be grabbed now: on the ground, not stunned,
## downed, rising, already in a throw, or invulnerable. Guarding doesn't help.
func can_be_grabbed(index: int) -> bool:
	var f: FighterState = fighters[index]
	if f.pos.y > 0 or is_invulnerable(index):
		return false
	match f.state:
		FighterState.State.IDLE, FighterState.State.WALK, FighterState.State.BLOCK, \
				FighterState.State.ATTACK, FighterState.State.DASH, FighterState.State.TRANSFORM, \
				FighterState.State.SIDESTEP:
			return true
	return false


## Applies this tick's grabs, after the hits: a thrower that was hit on the
## same tick loses its grab. Two fighters grabbing each other break apart.
func _apply_grabs(grabs: Array[Vector2i]) -> void:
	for g: Vector2i in grabs:
		var thrower: FighterState = fighters[g.x]
		var target: FighterState = fighters[g.y]
		if thrower.state != FighterState.State.ATTACK or not can_be_grabbed(g.y):
			continue
		if grabs.has(Vector2i(g.y, g.x)):
			if g.x < g.y:
				_push_apart(g.x, g.y, _data[g.x].get_move(thrower.move))
			continue
		_tag_combo_opener(g.y)
		thrower.hit_mask |= 1 << g.y
		thrower.vel = Vector3i.ZERO
		thrower.queued_move = FighterState.NO_MOVE
		thrower.state = FighterState.State.THROW
		thrower.state_frame = 0
		thrower.throw_from = thrower.facing
		thrower.throw_dir = -1
		for f: FighterState in [thrower, target]:
			f.throw_release_frame = 0
			f.throw_toss_frame = 0
		target.move = FighterState.NO_MOVE
		target.queued_move = FighterState.NO_MOVE
		target.exo_choice = FighterState.NO_FORM
		target.vel = Vector3i.ZERO
		target.knockback_speed = 0
		target.held_by = g.x
		target.facing = FixedMath.wrap_yaw(thrower.facing + FixedMath.YAW_HALF)
		target.state = FighterState.State.THROWN
		target.state_frame = 0


## A held fighter pressing any throw's buttons in the break window breaks it.
func _try_break_throw(index: int, input: InputFrame) -> void:
	var f: FighterState = fighters[index]
	if f.state != FighterState.State.THROWN:
		return
	var thrower: FighterState = fighters[f.held_by]
	var throw: MoveData = _data[f.held_by].get_move(thrower.move)
	if f.state_frame + 1 > throw.throw_break_window:
		return
	var pressed: int = input.presses(f.prev_buttons)
	if input.is_combo(pressed, throw.throw_input):
		_push_apart(f.held_by, index, throw)


## The thrower's direction input, from the press of the throw's buttons to
## the release (see MoveData's throw group). Runs before anyone moves, so both
## fighters see the release on the same tick.
func _update_throw_aim(index: int, input: InputFrame) -> void:
	var f: FighterState = fighters[index]
	if f.state != FighterState.State.THROW and f.state != FighterState.State.ATTACK:
		return
	var throw: MoveData = _data[index].get_move(f.move)
	if throw == null or not throw.is_throw() or f.throw_release_frame > 0:
		return
	if (f.throw_carried_dir >= 0 and (not input.moving
			or absi(FixedMath.yaw_delta(f.throw_carried_dir, input.move_dir)) >= THROW_DIR_CHANGE)):
		f.throw_carried_dir = -1
	if f.state != FighterState.State.THROW:
		return
	if input.moving and f.throw_carried_dir < 0:
		f.throw_dir = input.move_dir
	var frame: int = f.state_frame + 1  # The frame about to play.
	if frame <= throw.throw_break_window or (f.throw_dir < 0 and frame <= throw.throw_hold_frames):
		return
	if f.throw_dir < 0:
		# Out of time: the way that's still held from before, or straight ahead.
		f.throw_dir = input.move_dir if input.moving else f.throw_from
	var turn: int = absi(FixedMath.yaw_delta(f.throw_from, f.throw_dir))
	for other: FighterState in fighters:
		if other == f or (other.state == FighterState.State.THROWN and other.held_by == index):
			other.throw_release_frame = frame
			other.throw_toss_frame = frame + throw.throw_turn_frames * turn / FixedMath.YAW_HALF
			if other != f:
				other.juggle_yaw = f.throw_dir  # Flies head first, away from the thrower.


## A broken (or clashing) throw: both slide apart, briefly stuck.
func _push_apart(a: int, b: int, throw: MoveData) -> void:
	var dir: int = fighters[a].facing
	var to_b: Vector3i = fighters[b].pos - fighters[a].pos
	if to_b.x != 0 or to_b.z != 0:
		dir = FixedMath.yaw_toward(to_b.x, to_b.z, dir)
	for i: int in [a, b]:
		var f: FighterState = fighters[i]
		f.move = FighterState.NO_MOVE
		f.queued_move = FighterState.NO_MOVE
		f.held_by = -1
		f.vel = Vector3i.ZERO
		f.stun_frames = throw.throw_break_stun
		f.knockback_speed = throw.throw_break_pushback
		f.knockback_dir = dir if i == b else FixedMath.wrap_yaw(dir + FixedMath.YAW_HALF)
		f.state = FighterState.State.BLOCKSTUN
		f.state_frame = 0


## The thrower stands still, turning with the defender on the release.
func _update_throwing(f: FighterState) -> void:
	f.vel = Vector3i.ZERO
	f.facing = _throw_yaw(f, f.state_frame + 1)


## The frame (from the grab) the defender lands on, once released.
func _throw_landing_frame(thrower: FighterState, throw: MoveData) -> int:
	return thrower.throw_toss_frame + throw.throw_toss_frames - 1


## The thrower's facing on `frame` of the throw: eases round from throw_from
## to throw_dir between the release and the toss.
func _throw_yaw(thrower: FighterState, frame: int) -> int:
	if thrower.throw_release_frame == 0 or frame < thrower.throw_release_frame:
		return thrower.throw_from
	if frame >= thrower.throw_toss_frame:
		return thrower.throw_dir
	var n: int = thrower.throw_toss_frame - thrower.throw_release_frame
	var k: int = frame - thrower.throw_release_frame + 1
	var turn: int = FixedMath.yaw_delta(thrower.throw_from, thrower.throw_dir)
	return FixedMath.wrap_yaw(thrower.throw_from + turn * k * k * (3 * n - 2 * k) / (n * n * n))


## Where the thrown fighter is on `frame` of the throw (from the grab):
## see MoveData's throw group. Integer math only.
func _throw_path(thrower: FighterState, throw: MoveData, frame: int) -> Vector3i:
	var yaw: int = _throw_yaw(thrower, frame)
	var dist: int = throw.throw_hold_distance
	var height: int = throw.throw_lift * mini(frame, throw.throw_break_window) / throw.throw_break_window
	if thrower.throw_toss_frame > 0 and frame >= thrower.throw_toss_frame:
		var k: int = frame - thrower.throw_toss_frame + 1
		var m: int = throw.throw_toss_frames
		dist += (throw.throw_distance - dist) * k / m
		height = throw.throw_lift * (m - k) / m + 4 * throw.throw_arc_height * k * (m - k) / (m * m)
	return thrower.pos + Vector3i(FixedMath.forward_x(yaw, dist), height, FixedMath.forward_z(yaw, dist))


## Carried along the throw's path; the first few ticks close in on it from
## wherever the grab caught the fighter (no snap). Lands on the landing
## frame, taking the damage and a hard knockdown.
func _update_thrown(index: int) -> void:
	var f: FighterState = fighters[index]
	var thrower_index: int = f.held_by
	var thrower: FighterState = fighters[thrower_index]
	var throw: MoveData = _data[thrower_index].get_move(thrower.move)
	var frame: int = f.state_frame + 1
	var goal: Vector3i = _throw_path(thrower, throw, frame)
	if frame <= 3:
		goal = f.pos + (goal - f.pos) * frame / 4
	# Faces the thrower all the way round.
	f.facing = FixedMath.wrap_yaw(_throw_yaw(thrower, frame) + FixedMath.YAW_HALF)
	f.vel = goal - f.pos
	if thrower.throw_toss_frame == 0 or frame < _throw_landing_frame(thrower, throw):
		return
	# Landed: this tick's move puts it on the spot.
	f.pos = goal
	f.vel = Vector3i.ZERO
	f.held_by = -1
	f.hp = maxi(0, f.hp - _damage_taken(index, throw.damage))
	_count_combo_hit(index, throw.damage)
	thrower.mana = mini(thrower.mana + throw.mana_on_hit, _data[thrower_index].max_mana)
	if f.hp == 0:
		f.state = FighterState.State.KO
		f.state_frame = 0
	else:
		_knock_down(f, true)


func _move_of(f: FighterState) -> MoveData:
	return _data[fighters.find(f)].get_move(f.move)


## In a jump: one air attack (Punch / Kick), one air special and one air
## dash per jump; otherwise falling with the jump's momentum.
func _update_air(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	if _try_air_action(index, input, pressed):
		return
	f.vel.y -= d.gravity


## Starts an air attack, the air special or the air dash if pressed and not
## used yet this jump. Returns true if one started.
func _try_air_action(index: int, input: InputFrame, pressed: int) -> bool:
	var f: FighterState = fighters[index]
	var d: FighterData = _data[index]
	if (f.air_used & FighterState.AIR_USED_ATTACK) == 0:
		var attack: MoveData = null
		if (pressed & InputFrame.BUTTON_PUNCH) != 0:
			attack = d.air_punch
		elif (pressed & InputFrame.BUTTON_KICK) != 0:
			attack = d.air_kick
		if attack != null:
			f.air_used |= FighterState.AIR_USED_ATTACK
			_start_air_move(f, d.move_id(attack), input)
			return true
	if d.scroll == null:
		return false
	var special: MoveData = d.scroll.air_special
	if ((pressed & InputFrame.BUTTON_SPECIAL) != 0 and special != null
			and (f.air_used & FighterState.AIR_USED_SPECIAL) == 0 and can_start(index, special)):
		f.air_used |= FighterState.AIR_USED_SPECIAL
		_start_air_move(f, d.move_id(special), input)
		return true
	if (pressed & InputFrame.BUTTON_DASH) != 0 and f.state == FighterState.State.AIR and (f.air_used & FighterState.AIR_USED_DASH) == 0:
		f.air_used |= FighterState.AIR_USED_DASH
		if input.moving:
			f.facing = input.move_dir
		f.vel = Vector3i(FixedMath.forward_x(f.facing, d.scroll.air_dash_speed), 0,
				FixedMath.forward_z(f.facing, d.scroll.air_dash_speed))
		_set_state(f, FighterState.State.DASH)
		return true
	return false


## Starts an air move: a held direction aims it; it keeps the jump's
## momentum, or stops dead if it hangs.
func _start_air_move(f: FighterState, move_id: int, input: InputFrame) -> void:
	if input.moving:
		f.facing = input.move_dir
	if _data[fighters.find(f)].get_move(move_id).hang:
		f.vel = Vector3i.ZERO
	f.move = move_id
	f.queued_move = FighterState.NO_MOVE
	f.hit_mask = 0
	f.state = FighterState.State.ATTACK
	f.state_frame = 0


## A rising move still in the air waits on its last air frame until it lands.
func _hold_rising_move(f: FighterState) -> void:
	if f.state != FighterState.State.ATTACK or f.pos.y <= 0:
		return
	var move: MoveData = _move_of(f)
	if move != null and move.is_rising():
		f.state_frame = mini(f.state_frame, move.last_air_frame())


## An air move's motion each tick: falls with its momentum, or hangs. A
## rising move jumps on its first active frame, then falls.
func _update_air_move(f: FighterState, d: FighterData) -> void:
	var move: MoveData = d.get_move(f.move)
	if move != null and move.is_rising():
		if f.pos.y > 0:
			f.vel.y -= d.gravity
		elif f.state_frame + 1 == move.startup + 1:
			f.vel.y = move.rise_velocity
		return
	if move == null or not move.air_move or f.pos.y <= 0:
		return
	if move.hang:
		f.vel = Vector3i.ZERO
	else:
		f.vel.y -= d.gravity


## The air dash: level flight for air_dash_frames (an air attack or the air
## special can cut in), then falls carrying air_dash_end_speed.
func _update_air_dash(index: int, input: InputFrame, pressed: int) -> void:
	var f: FighterState = fighters[index]
	var scroll: ScrollData = _data[index].scroll
	if _try_air_action(index, input, pressed):
		return
	if f.state_frame + 1 <= scroll.air_dash_frames:
		f.vel = Vector3i(FixedMath.forward_x(f.facing, scroll.air_dash_speed), 0,
				FixedMath.forward_z(f.facing, scroll.air_dash_speed))
		return
	f.vel = Vector3i(FixedMath.forward_x(f.facing, scroll.air_dash_end_speed), 0,
			FixedMath.forward_z(f.facing, scroll.air_dash_end_speed))
	_set_state(f, FighterState.State.AIR)
