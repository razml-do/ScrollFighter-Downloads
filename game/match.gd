class_name Match
extends Node
## Owns the CombatSim and steps it once per physics tick (60 Hz).
## Each tick: sample local input -> sim.step() -> push the new state to views.
## Views and the camera only receive state from here; they never write to the sim.
##
## Online (F10, or --host[=port] / --join=address[:port], with --delay=N
## for the input delay): the same training arena, but player 2 is the other
## player. A RollbackSession runs the sim from both players' inputs, NetLink
## carries them. The dummy and CPU settings don't apply; F5 (damage) is
## shared, either player can flip it. Both sides record the battle log, from
## confirmed frames only. --online-bot lets the CPU play this side (for
## testing the connection with two copies of the game).

const PLAYER_SPAWN: Vector3i = Vector3i(0, 0, 3000)
const DUMMY_SPAWN: Vector3i = Vector3i(0, 0, 0)
const TICK_RATE: int = 60

@export var player_data: FighterData
@export var dummy_data: FighterData
@export var player_view: FighterView
@export var dummy_view: FighterView
@export var camera: FollowCamera
@export var projectile_views: ProjectileViews
@export var sound_effects: SoundEffects
## When true the dummy holds block. F2 toggles it.
@export var dummy_blocks: bool = false
## When true the dummy bursts once a combo has done this much damage
## (0 = never). F3 toggles it, for practising baiting the burst.
@export var dummy_bursts: bool = false
@export var dummy_burst_after_damage: int = 90
## When true the dummy jabs every dummy_attack_interval ticks, aimed at the
## player wherever they are. F4 toggles it, for practising aiming the guard.
@export var dummy_attacks: bool = false
@export_range(20, 600) var dummy_attack_interval: int = 45
## What the dummy does when knocked down (F6 cycles), for practising oki.
enum Wakeup { STAY_DOWN, QUICK_STAND, BACK_ROLL, SIDE_ROLL, TECH_ROLL, GETUP_KICK }
const WAKEUP_NAMES: Array[String] = ["stays down", "quick stands", "rolls back", "rolls sideways",
		"tech rolls", "get-up kicks"]
@export var dummy_wakeup: Wakeup = Wakeup.STAY_DOWN
## The dummy breaks every throw (F7), a few ticks into the hold.
@export var dummy_breaks_throws: bool = false
const THROW_BREAK_DELAY: int = 8

## When true a simple CPU opponent (OpponentBot) plays the dummy instead,
## ignoring the dummy settings above. F9 toggles it.
@export var cpu_opponent: bool = false
var _opponent := OpponentBot.new(1)

## The dummy's HP when its current combo started (input logic only, not sim state).
var _dummy_combo_start_hp: int = 0

## Debug: plays player 1 when the game is started with --autoplay=<style>.
var _bot: AutoplayBot

## Records every match (not autoplay runs) to battle_logs/ for BattleReport.
## Saved at each round end and when the game closes.
@export var record_battle_log: bool = true
var _log: BattleLog

var sim: CombatSim
var _views: Array[FighterView] = []

## Online play (null / inactive when offline).
var net: NetLink
var session: RollbackSession
## The fighter this machine plays (0 offline; 0 host, 1 guest online).
var local_index: int = 0
var _toggle_damage_pending: bool = false
## Why the last online match ended, for the HUD ("" = none).
var online_message: String = ""
## --online-bot: the CPU plays the local side online.
var _online_bot: OpponentBot


func _ready() -> void:
	assert(Engine.physics_ticks_per_second == TICK_RATE, "The sim expects 60 physics ticks per second.")
	for data: FighterData in [player_data, dummy_data]:
		for problem: String in data.validate():
			push_error("%s: %s" % [data.resource_path, problem])
	sim = _new_sim()

	var style: String = AutoplayBot.requested_style()
	if style != "":
		_bot = AutoplayBot.new(style)
		camera.yaw = PI / 2.0  # Side-on, to see heights and distances.

	_begin_log()
	_views = [player_view, dummy_view]
	for i: int in _views.size():
		_views[i].setup(sim.data_for(i))
		_views[i].push_state(sim.fighters[i])

	net = NetLink.new()
	net.name = "NetLink"
	add_child(net)
	net.started.connect(_on_online_started)
	net.stopped.connect(_on_online_stopped)
	_start_online_from_command_line()


func _new_sim() -> CombatSim:
	var s := CombatSim.new()
	# The player starts facing the dummy (-Z); the dummy faces back.
	s.add_fighter(player_data, PLAYER_SPAWN, 0)
	s.add_fighter(dummy_data, DUMMY_SPAWN, FixedMath.YAW_HALF)
	return s


func _begin_log() -> void:
	_log = null
	if not record_battle_log or _bot != null:
		return
	_log = BattleLog.new()
	_log.begin(sim, [PLAYER_SPAWN, DUMMY_SPAWN], [0, FixedMath.YAW_HALF])
	_log_round = sim.round_number
	if is_online():
		_log.path = _log.path.trim_suffix(".json") + "_online_p%d.json" % (local_index + 1)
		_log.note(0, "online", true)
		_log.note(0, "local player", local_index + 1)
		_log.note(0, "input delay", session.input_delay)
	else:
		_log.note(0, "cpu", cpu_opponent)


## Saves the battle log if it has at least `min_ticks` in it.
func _save_log(min_ticks: int = BattleLog.CHECKSUM_INTERVAL) -> void:
	if _log != null and _log.ticks >= min_ticks:
		_log.save()


# --- Online -------------------------------------------------------------------

func is_online() -> bool:
	return session != null


## What to call fighter `i` on the HUD.
func fighter_name(i: int) -> String:
	if is_online():
		return "P%d%s" % [i + 1, " (you)" if i == local_index else ""]
	if i == 0:
		return "P1"
	return "CPU" if cpu_opponent else "Dummy"


func host_online(port: int = NetLink.DEFAULT_PORT, delay: int = 2) -> bool:
	online_message = ""
	return net.host(port, delay)


func join_online(address: String, port: int = NetLink.DEFAULT_PORT, delay: int = 2) -> bool:
	online_message = ""
	return net.join(address, port, delay)


func leave_online() -> void:
	net.stop("left the match")


func _start_online_from_command_line() -> void:
	var delay: int = 2
	var host_port: int = -1
	var join_to: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--delay="):
			delay = clampi(arg.trim_prefix("--delay=").to_int(), 0, 8)
		elif arg == "--host":
			host_port = NetLink.DEFAULT_PORT
		elif arg.begins_with("--host="):
			host_port = arg.trim_prefix("--host=").to_int()
		elif arg.begins_with("--join="):
			join_to = arg.trim_prefix("--join=")
		elif arg == "--online-bot":
			_online_bot = OpponentBot.new(0, 17)
	if host_port > 0:
		host_online(host_port, delay)
	elif join_to != "":
		var parts: PackedStringArray = join_to.rsplit(":", true, 1)
		var port: int = parts[1].to_int() if parts.size() == 2 and parts[1].is_valid_int() else NetLink.DEFAULT_PORT
		join_online(parts[0] if parts.size() == 2 and parts[1].is_valid_int() else join_to, port, delay)


## Both sides start a fresh match in the training arena.
func _on_online_started(p_local_index: int, delay: int) -> void:
	_save_log(10 * TICK_RATE)  # Not the few seconds spent waiting to connect.
	local_index = p_local_index
	cpu_opponent = false
	_toggle_damage_pending = false
	sim = _new_sim()
	session = RollbackSession.new(sim, local_index, delay)
	session.on_confirmed = _on_frame_confirmed
	net.session = session
	_begin_log()
	if _online_bot != null:
		_online_bot = OpponentBot.new(local_index, 17 + local_index)
	camera.target = _views[local_index]
	camera.yaw = 0.0 if local_index == 0 else PI
	get_window().title = "ScrollFighter - online P%d" % (local_index + 1)
	for i: int in _views.size():
		_views[i].push_state(sim.fighters[i])


## Back to offline training (a fresh match).
func _on_online_stopped(reason: String) -> void:
	if session == null:
		online_message = reason
		return
	_save_log()
	session = null
	local_index = 0
	online_message = reason
	sim = _new_sim()
	_begin_log()
	camera.target = _views[0]
	camera.yaw = 0.0
	get_window().title = "ScrollFighter"


## A frame both sides now agree on: into the battle log, and its checksum to
## the other side now and then.
func _on_frame_confirmed(frame: int, code0: int, code1: int, after: CombatSim) -> void:
	if ((code0 | code1) & RollbackSession.META_TOGGLE_DAMAGE) != 0 and _log != null:
		_log.note(frame, "damage", after.damage_enabled)
	if _log != null:
		var round_before: int = _log_round
		_log.record_codes(code0 & RollbackSession.INPUT_MASK, code1 & RollbackSession.INPUT_MASK, after)
		_log_round = after.round_number
		if after.round_number != round_before:
			_log.save()
	if (frame + 1) % BattleLog.CHECKSUM_INTERVAL == 0:
		net.send_checksum(frame, after.to_array().hash())


var _log_round: int = 1


func _online_tick() -> void:
	# After a wait the last input is still unplayed: sample no new one.
	if session.wants_local_input():
		var input: InputFrame = _online_bot.next_input(session.sim) if _online_bot != null else InputSampler.sample(camera.yaw)
		var code: int = BattleLog.encode_input(input)
		if _toggle_damage_pending:
			code |= RollbackSession.META_TOGGLE_DAMAGE
			_toggle_damage_pending = false
		session.add_local_input(code)
	net.send_inputs()
	if session == null:
		return  # Timed out just now.
	session.advance()
	sim = session.sim


func _unhandled_input(event: InputEvent) -> void:
	if is_online():
		# Only the shared setting; it travels with this player's input.
		if event.is_action_pressed(&"toggle_damage"):
			_toggle_damage_pending = true
		return
	if event.is_action_pressed(&"toggle_dummy_block"):
		dummy_blocks = not dummy_blocks
		_note("dummy blocks", dummy_blocks)
	if event.is_action_pressed(&"toggle_dummy_burst"):
		dummy_bursts = not dummy_bursts
		_note("dummy bursts", dummy_bursts)
	if event.is_action_pressed(&"toggle_dummy_attack"):
		dummy_attacks = not dummy_attacks
		_note("dummy attacks", dummy_attacks)
	if event.is_action_pressed(&"toggle_dummy_breaks_throws"):
		dummy_breaks_throws = not dummy_breaks_throws
		_note("dummy breaks throws", dummy_breaks_throws)
	if event.is_action_pressed(&"cycle_dummy_wakeup"):
		dummy_wakeup = ((dummy_wakeup + 1) % WAKEUP_NAMES.size()) as Wakeup
		_note("dummy wakeup", WAKEUP_NAMES[dummy_wakeup])
	if event.is_action_pressed(&"toggle_cpu_opponent"):
		cpu_opponent = not cpu_opponent
		_note("cpu", cpu_opponent)
	if event.is_action_pressed(&"toggle_damage"):
		# A match rule, so it lives in the sim (and in its snapshots).
		sim.damage_enabled = not sim.damage_enabled
		_note("damage", sim.damage_enabled)


func _physics_process(_delta: float) -> void:
	if is_online():
		_online_tick()
		_push_views()
		return
	var dummy_input: InputFrame = _opponent.next_input(sim) if cpu_opponent else _dummy_input()
	var p1: InputFrame = _bot.next_input(sim) if _bot != null else InputSampler.sample(camera.yaw)
	var inputs: Array[InputFrame] = [p1, dummy_input]
	var round_before: int = sim.round_number
	sim.step(inputs)
	if _log != null:
		_log.record(inputs, sim)
		if sim.round_number != round_before:
			_log.save()
	_push_views()


func _push_views() -> void:
	for i: int in _views.size():
		_views[i].push_state(sim.fighters[i])
	if projectile_views != null:
		projectile_views.push_state(sim)
	if sound_effects != null:
		sound_effects.push_state(sim)


## Records a setting change in the battle log (before the next tick).
func _note(name: String, value: Variant) -> void:
	if _log != null:
		_log.note(sim.tick, name, value)


func _exit_tree() -> void:
	_save_log()


## The dummy's input this tick. When jabbing, the punch press also holds the
## direction toward the player, which aims the jab (only on that tick, so
## the dummy never walks).
func _dummy_input() -> InputFrame:
	var dummy: FighterState = sim.fighters[1]
	if dummy.state == FighterState.State.DOWN:
		return _dummy_wakeup_input(dummy)
	if dummy.state == FighterState.State.THROWN:
		# Press the throw's own buttons to break it (or do nothing).
		var thrower: FighterState = sim.fighters[dummy.held_by]
		var throw: MoveData = sim.data_for(dummy.held_by).get_move(thrower.move)
		var press: bool = dummy_breaks_throws and dummy.state_frame >= THROW_BREAK_DELAY
		return InputFrame.new(false, 0, throw.throw_input if press else 0)
	var buttons: int = _dummy_buttons()
	if not dummy_attacks or sim.tick % dummy_attack_interval != 0:
		return InputFrame.new(false, 0, buttons)
	var to_player: Vector3i = sim.fighters[0].pos - sim.fighters[1].pos
	var aim: int = FixedMath.yaw_toward(to_player.x, to_player.z, sim.fighters[1].facing)
	return InputFrame.new(true, aim, buttons | InputFrame.BUTTON_PUNCH)


## The dummy's input while lying down, per dummy_wakeup. Directions are
## relative to the player: back = away from them, sideways = to their left.
## Presses alternate with releases so each one registers.
func _dummy_wakeup_input(dummy: FighterState) -> InputFrame:
	var to_player: Vector3i = sim.fighters[0].pos - dummy.pos
	var toward: int = FixedMath.yaw_toward(to_player.x, to_player.z, dummy.facing)
	var away: int = FixedMath.wrap_yaw(toward + FixedMath.YAW_HALF)
	var side: int = FixedMath.wrap_yaw(toward + FixedMath.YAW_QUARTER)
	var press: bool = sim.tick % 2 == 0
	match dummy_wakeup:
		Wakeup.QUICK_STAND:
			return InputFrame.new(false, 0, InputFrame.BUTTON_BLOCK)
		Wakeup.BACK_ROLL:
			return InputFrame.new(true, away, 0)
		Wakeup.SIDE_ROLL:
			return InputFrame.new(true, side, 0)
		Wakeup.TECH_ROLL:
			return InputFrame.new(true, side, InputFrame.BUTTON_DASH if press else 0)
		Wakeup.GETUP_KICK:
			return InputFrame.new(true, toward, InputFrame.BUTTON_KICK if press else 0)
	return InputFrame.new()


## The dummy's buttons this tick, decided from the last tick's state (like a
## player reacting to what they see): block if set to, and burst once a combo
## has done enough damage if set to.
func _dummy_buttons() -> int:
	var buttons: int = InputFrame.BUTTON_BLOCK if dummy_blocks else 0
	var dummy: FighterState = sim.fighters[1]
	if not sim.is_in_combo(1):
		_dummy_combo_start_hp = dummy.hp
	elif dummy_bursts and _dummy_combo_start_hp - dummy.hp >= dummy_burst_after_damage:
		buttons |= InputFrame.BUTTON_SPECIAL | InputFrame.BUTTON_DASH
	return buttons
