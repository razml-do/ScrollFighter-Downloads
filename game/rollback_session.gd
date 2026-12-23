class_name RollbackSession
extends RefCounted
## Rollback netcode for one 2-player match, with no networking of its own:
## the caller feeds it the local player's input each tick and the remote
## player's inputs as they arrive (NetLink does that), and it keeps `sim`
## running.
##
## - Input delay: a local input sampled now plays `input_delay` frames
##   later, which hides that much latency without any rollback.
## - Prediction: a remote input that hasn't arrived yet is guessed (the last
##   one received is held), so the game never waits for the network.
## - Rollback: when the real remote input differs from the guess, the sim
##   goes back to the snapshot before that frame and replays up to now.
## - It won't run more than MAX_PREDICTION frames past the last confirmed
##   remote input (it stalls instead), and it gives up a frame now and then
##   when it's running ahead of the other side, so both stay in step.
## - `on_confirmed` is called for every frame, in order, once both inputs are
##   final and the sim has played it with them: (frame, code0, code1,
##   state after the frame). The battle log records from there, so it only
##   ever holds what really happened.
##
## Input codes are BattleLog.encode_input values, plus META_TOGGLE_DAMAGE:
## a match setting change carried in the input, so both sides (and replays
## after a rollback) apply it on the same frame.

const MAX_PREDICTION: int = 8
const META_TOGGLE_DAMAGE: int = 1 << 24
const INPUT_MASK: int = (1 << 24) - 1
## Frames between sync stalls, at most one per this many.
const SYNC_STALL_SPACING: int = 6

var sim: CombatSim
var local_index: int = 0
var input_delay: int = 2
## Called as on_confirmed.call(frame, code0, code1, state_after).
var on_confirmed: Callable

## Frames played so far (= sim.tick): the next frame to play.
var frame: int = 0
## frame -> code, per player.
var _inputs: Array[Dictionary] = [{}, {}]
## Highest frame up to which every remote input has arrived (-1 = none).
var remote_confirmed: int = -1
## The remote input each played frame used (real or guessed).
var _used_remote: Dictionary = {}
## frame -> the sim before that frame was played.
var _snapshots: Dictionary = {}
## Earliest played frame found to have used a wrong guess (-1 = none).
var _mismatch: int = -1
## Next frame to hand to on_confirmed.
var _next_confirm: int = 0
## Next local frame to be given an input.
var _local_next: int = 0
## The remote side's frame and how far it said it was ahead of us.
var _remote_frame: int = 0
var _remote_advantage: int = 0
var _last_sync_stall: int = -100

## Stats, for the HUD.
var rollbacks: int = 0
var rollback_frames: int = 0
var max_rollback: int = 0
var stalls: int = 0


func _init(p_sim: CombatSim, p_local_index: int, p_input_delay: int = 2) -> void:
	sim = p_sim
	local_index = p_local_index
	input_delay = maxi(0, p_input_delay)
	frame = sim.tick
	_next_confirm = frame
	# The first `input_delay` frames have no input from either side.
	for i: int in 2:
		for f: int in input_delay:
			_inputs[i][frame + f] = 0
	_local_next = frame + input_delay
	remote_confirmed = frame + input_delay - 1


func remote_index() -> int:
	return 1 - local_index


## The local player's input sampled this tick (plays input_delay frames
## from now). Returns the frame it was given.
func add_local_input(code: int) -> int:
	var f: int = _local_next
	_inputs[local_index][f] = code
	_local_next += 1
	return f


## The local inputs from frame `from` on (for sending), at most `count`.
func local_inputs_from(from: int, count: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	var f: int = from
	while f < _local_next and out.size() < count:
		out.append(_inputs[local_index].get(f, 0))
		f += 1
	return out


## The last frame we have a local input for.
func local_last_frame() -> int:
	return _local_next - 1


## Remote inputs for frames start, start + 1, ... (duplicates are fine), and
## where the remote side is: its current frame and its frame advantage.
func add_remote_inputs(start: int, codes: PackedInt64Array, remote_frame: int = -1, remote_advantage: int = 0) -> void:
	var r: Dictionary = _inputs[remote_index()]
	for k: int in codes.size():
		var f: int = start + k
		if f <= remote_confirmed or r.has(f):
			continue
		r[f] = codes[k]
		if f < frame and _used_remote.get(f, codes[k]) != codes[k] and (_mismatch < 0 or f < _mismatch):
			_mismatch = f
	while r.has(remote_confirmed + 1):
		remote_confirmed += 1
	if remote_frame >= 0:
		_remote_frame = maxi(_remote_frame, remote_frame)
		_remote_advantage = remote_advantage
	_flush_confirmed()


## How many frames we're ahead of the remote side (by what it last told us).
func local_advantage() -> int:
	return frame - _remote_frame


## One tick of the game clock: rolls back if needed, then plays the next
## frame unless it has to wait. Returns true if a new frame was played.
func advance() -> bool:
	if _mismatch >= 0:
		_rollback()
	if not _inputs[local_index].has(frame):
		stalls += 1
		return false
	if frame - remote_confirmed > MAX_PREDICTION:
		stalls += 1
		return false
	# Running ahead of the other side: let it catch up, a frame at a time.
	if (local_advantage() - _remote_advantage) / 2 >= 1 and frame - _last_sync_stall >= SYNC_STALL_SPACING:
		_last_sync_stall = frame
		stalls += 1
		return false
	_play_frame()
	_flush_confirmed()
	return true


func _play_frame() -> void:
	_snapshots[frame] = sim.clone()
	var codes: Array[int] = [0, 0]
	codes[local_index] = _inputs[local_index][frame]
	codes[remote_index()] = _remote_input_for(frame)
	_used_remote[frame] = codes[remote_index()]
	if ((codes[0] | codes[1]) & META_TOGGLE_DAMAGE) != 0:
		sim.damage_enabled = not sim.damage_enabled
	var inputs: Array[InputFrame] = [BattleLog.decode_input(codes[0] & INPUT_MASK),
			BattleLog.decode_input(codes[1] & INPUT_MASK)]
	sim.step(inputs)
	frame += 1


## The real remote input if it's here, else the guess: the last one received.
func _remote_input_for(f: int) -> int:
	var r: Dictionary = _inputs[remote_index()]
	if r.has(f):
		return r[f]
	# A guess never repeats a one-off setting change.
	return int(r.get(remote_confirmed, 0)) & INPUT_MASK


func _rollback() -> void:
	var target: int = frame
	var back: int = frame - _mismatch
	rollbacks += 1
	rollback_frames += back
	max_rollback = maxi(max_rollback, back)
	sim = (_snapshots[_mismatch] as CombatSim).clone()
	frame = _mismatch
	_mismatch = -1
	while frame < target:
		_play_frame()


## Hands every newly final frame to on_confirmed, and drops what's no longer
## needed.
func _flush_confirmed() -> void:
	while _next_confirm < frame and _next_confirm <= remote_confirmed and (_mismatch < 0 or _next_confirm < _mismatch):
		var f: int = _next_confirm
		var after: CombatSim = sim if f + 1 == frame else _snapshots[f + 1]
		if on_confirmed.is_valid():
			var codes: Array[int] = [0, 0]
			codes[local_index] = _inputs[local_index][f]
			codes[remote_index()] = _inputs[remote_index()][f]
			on_confirmed.call(f, codes[0], codes[1], after)
		_next_confirm += 1
	# Keep snapshots from the oldest frame that could still be rolled back to.
	var keep_from: int = mini(_next_confirm, remote_confirmed + 1)
	for f: int in _snapshots.keys():
		if f < keep_from:
			_snapshots.erase(f)
	for f: int in _used_remote.keys():
		if f < keep_from:
			_used_remote.erase(f)
	for i: int in 2:
		for f: int in _inputs[i].keys():
			if f < keep_from - MAX_PREDICTION * 8:
				_inputs[i].erase(f)
