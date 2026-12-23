class_name SoundEffects
extends Node
## Plays placeholder sound effects by watching the simulation: each tick it
## compares every fighter's state with the previous tick's and plays a sound
## for what changed (a move started, a hit landed, a landing...). It only
## reads the sim; nothing in the sim knows sounds exist.
## With rollback later, a re-simulated tick must not replay its sounds: feed
## this only confirmed or newly predicted ticks.

const VOICES: int = 12
## Random pitch spread per play (presentation only, never the sim).
const PITCH_SPREAD: float = 0.06

var _sounds: Dictionary[StringName, AudioStreamWAV] = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _rng := RandomNumberGenerator.new()
## Last tick's fighter states (copies).
var _prev: Array[FighterState] = []
var _last_projectile_id: int = 0
## The sounds started by the last push_state (for tests and debugging).
var played: Array[StringName] = []


func _ready() -> void:
	_sounds = SfxBank.build()
	for i: int in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


## Called by Match once per tick, after the sim stepped.
func push_state(sim: CombatSim) -> void:
	played.clear()
	if _prev.size() == sim.fighters.size():
		for i: int in sim.fighters.size():
			_fighter_sounds(sim, i, _prev[i], sim.fighters[i])
	_prev.clear()
	for f: FighterState in sim.fighters:
		_prev.append(f.clone())
	for p: ProjectileState in sim.projectiles:
		if p.id > _last_projectile_id:
			_last_projectile_id = p.id
			play(&"projectile")


func play(sound: StringName, pitch: float = 1.0) -> void:
	played.append(sound)
	if _players.is_empty():
		return  # Not in the tree (tests).
	var player: AudioStreamPlayer = _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _sounds[sound]
	player.pitch_scale = pitch * _rng.randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	player.play()


func _fighter_sounds(sim: CombatSim, index: int, prev: FighterState, cur: FighterState) -> void:
	const S := FighterState.State
	# A hit or block sets state_frame to 0 after everyone moved, so it is still
	# 0 when the tick ends. Hitstop keeps it there: only count it once.
	if cur.state_frame == 0 and (prev.state_frame != 0 or cur.hitstop >= prev.hitstop):
		match cur.state:
			S.BLOCKSTUN:
				play(&"block")
			S.HITSTUN, S.KO, S.DOWN, S.WALL_SPLAT:
				var heavy: bool = cur.state != S.HITSTUN or (cur.launched and not prev.launched) \
						or (cur.hard_knockdown and not prev.hard_knockdown)
				play(&"hit_heavy" if heavy else &"hit_light")
			S.THROW:
				play(&"grab")

	# Hits on a staggering fighter don't restart its state: go by the combo.
	if cur.state == S.WALL_STAGGER and prev.state == S.WALL_STAGGER and cur.combo_hits > prev.combo_hits:
		play(&"hit_heavy")

	var entered: bool = cur.state != prev.state
	if cur.state == S.ATTACK and (entered or cur.move != prev.move or cur.state_frame < prev.state_frame):
		_move_sound(sim.data_for(index), cur.move)
	if not entered:
		if prev.pos.y > 0 and cur.pos.y == 0 and (cur.state == S.IDLE or cur.state == S.WALK):
			play(&"land")
		return
	match cur.state:
		S.AIR:
			if prev.pos.y == 0 and cur.vel.y > 0:
				play(&"jump")
		S.DASH:
			play(&"dash")
		S.ROLL:
			play(&"roll")
		S.DOWN:
			if prev.state != S.ROLL:
				play(&"knockdown")
		S.TRANSFORM:
			play(&"transform")
		S.WALL_SPLAT, S.WALL_STAGGER:
			play(&"wall_splat")
		S.KO:
			play(&"ko")
		S.IDLE, S.WALK, S.BLOCK:
			if prev.pos.y > 0 and cur.pos.y == 0:
				play(&"land")


## The swing sound for a move that just started. Projectile moves stay quiet
## here: the projectile makes its own sound when it appears.
func _move_sound(data: FighterData, move_id: int) -> void:
	var move: MoveData = data.get_move(move_id)
	if move == null or move.projectile != null:
		return
	if move == data.burst:
		play(&"burst")
		return
	var heavy: bool = move.launch_velocity > 0 or move.knockdown or String(move.move_name).contains("kick")
	play(&"swing_heavy" if heavy else &"swing_light", 0.9 if move.air_move else 1.0)
