class_name NetLink
extends Node
## The network side of online play: one player hosts (player 1), the other
## joins (player 2), over ENet (UDP). Not part of the sim, and knows nothing
## about the game: it connects, checks both sides run the same game
## (handshake), then carries inputs, frame info and checksums between the
## two RollbackSessions. Match owns it.
##
## Packets (var_to_bytes of an Array, first item the type):
## - HELLO [type, protocol, fingerprint, input_delay]: guest -> host on
##   connect; the host answers START or REJECT.
## - START [type, input_delay]: host -> guest; both start the match.
## - REJECT [type, reason]
## - INPUTS [type, start frame, codes, sender's frame, sender's advantage,
##   ack]: every tick, unreliable. Carries every local input the other side
##   hasn't acknowledged yet (so lost packets don't matter).
## - CHECKSUM [type, frame, hash]: every confirmed CHECKSUM_INTERVAL frames,
##   reliable; a mismatch means a desync.

signal started(local_index: int, input_delay: int)
signal stopped(reason: String)
signal desynced(frame: int)

const DEFAULT_PORT: int = 7777
const PROTOCOL: int = 2
const MAX_SEND: int = 60
## Ticks without hearing from the other side before giving up.
const TIMEOUT_TICKS: int = 300

enum Packet { HELLO, START, REJECT, INPUTS, CHECKSUM }
enum Status { OFFLINE, HOSTING, JOINING, PLAYING }

var status: Status = Status.OFFLINE
var status_text: String = ""
var session: RollbackSession
var input_delay: int = 2

var _peer: ENetMultiplayerPeer
var _remote_id: int = 0
## Highest remote input frame we've received (sent back as the ack).
var _remote_ack: int = -1
## Highest of our frames the remote side has acknowledged.
var _local_acked: int = -1
var _silent_ticks: int = 0
var _local_checksums: Dictionary = {}
var _remote_checksums: Dictionary = {}
var desync_frame: int = -1


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_packet.connect(_on_packet)


func _exit_tree() -> void:
	# Close the connection before the engine tears down (and tell the other
	# side), without telling Match (it's going away too).
	for c: Array in [[multiplayer.peer_connected, _on_peer_connected],
			[multiplayer.peer_disconnected, _on_peer_disconnected],
			[multiplayer.connection_failed, _on_connection_failed],
			[multiplayer.server_disconnected, _on_server_disconnected],
			[multiplayer.peer_packet, _on_packet]]:
		var sig: Signal = c[0]
		if sig.is_connected(c[1]):
			sig.disconnect(c[1])
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	session = null
	status = Status.OFFLINE


func _on_connection_failed() -> void:
	_stop_later("couldn't connect")


func _on_server_disconnected() -> void:
	_stop_later("the host left")


func is_active() -> bool:
	return status != Status.OFFLINE


func host(port: int = DEFAULT_PORT, delay: int = 2) -> bool:
	stop("")
	input_delay = delay
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_server(port, 1)
	if err != OK:
		status_text = "can't host on port %d (%s)" % [port, error_string(err)]
		_peer = null
		return false
	multiplayer.multiplayer_peer = _peer
	status = Status.HOSTING
	status_text = "hosting on port %d, waiting for a player" % port
	return true


func join(address: String, port: int = DEFAULT_PORT, delay: int = 2) -> bool:
	stop("")
	input_delay = delay
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_client(address, port)
	if err != OK:
		status_text = "can't connect to %s:%d (%s)" % [address, port, error_string(err)]
		_peer = null
		return false
	multiplayer.multiplayer_peer = _peer
	status = Status.JOINING
	status_text = "connecting to %s:%d" % [address, port]
	return true


## Ends the connection (if any) and goes offline.
func stop(reason: String) -> void:
	var was_playing: bool = status == Status.PLAYING
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_peer = null
	_remote_id = 0
	session = null
	status = Status.OFFLINE
	if reason != "":
		status_text = reason
	if was_playing or reason != "":
		stopped.emit(reason)


## For stopping from inside a network signal: the engine is still using the
## connection there, and closing it at once crashes the game. Waits until the
## signal is over; only the first reason counts.
func _stop_later(reason: String) -> void:
	(func() -> void:
		if is_active():
			stop(reason)).call_deferred()


## Round-trip time to the other side in ms (0 if not connected).
func ping_ms() -> int:
	if _peer == null or _remote_id == 0:
		return 0
	var p: ENetPacketPeer = _peer.get_peer(_remote_id)
	return int(p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) if p != null else 0


## Called by Match once per tick, after adding the local input to `session`
## and before advancing it: sends what the other side still needs.
func send_inputs() -> void:
	if status != Status.PLAYING or session == null:
		return
	# Everything not yet acknowledged, up to the last MAX_SEND inputs.
	var start: int = maxi(_local_acked + 1, session.local_last_frame() - MAX_SEND + 1)
	var codes: PackedInt64Array = session.local_inputs_from(start, MAX_SEND)
	_send([Packet.INPUTS, start, codes, session.frame, session.local_advantage(), _remote_ack],
			MultiplayerPeer.TRANSFER_MODE_UNRELIABLE)
	_silent_ticks += 1
	if _silent_ticks > TIMEOUT_TICKS:
		stop("the other player stopped responding")


## Records our checksum for a confirmed frame and sends it.
func send_checksum(frame: int, value: int) -> void:
	_local_checksums[frame] = value
	_send([Packet.CHECKSUM, frame, value], MultiplayerPeer.TRANSFER_MODE_RELIABLE)
	_compare_checksum(frame)


func _send(data: Array, mode: MultiplayerPeer.TransferMode) -> void:
	if _peer == null or _remote_id == 0:
		return
	(multiplayer as SceneMultiplayer).send_bytes(var_to_bytes(data), _remote_id, mode)


func _on_peer_connected(id: int) -> void:
	if _remote_id != 0:
		return
	_remote_id = id
	if status == Status.JOINING:
		status_text = "connected, checking versions"
		_send([Packet.HELLO, PROTOCOL, NetLink.game_fingerprint(), input_delay], MultiplayerPeer.TRANSFER_MODE_RELIABLE)


func _on_peer_disconnected(id: int) -> void:
	if id != _remote_id:
		return
	if status == Status.HOSTING:
		_remote_id = 0  # Never started: keep waiting.
		return
	_stop_later("the other player left")


func _on_packet(id: int, bytes: PackedByteArray) -> void:
	if id != _remote_id:
		return
	var data: Variant = bytes_to_var(bytes)
	if not data is Array or (data as Array).is_empty():
		return
	var p: Array = data
	match int(p[0]):
		Packet.HELLO:
			if status != Status.HOSTING:
				return
			if int(p[1]) != PROTOCOL or int(p[2]) != NetLink.game_fingerprint():
				_send([Packet.REJECT, "different game versions (both need the same commit)"], MultiplayerPeer.TRANSFER_MODE_RELIABLE)
				status_text = "a player joined with a different game version"
				return
			_send([Packet.START, input_delay], MultiplayerPeer.TRANSFER_MODE_RELIABLE)
			_begin(0, input_delay)
		Packet.START:
			if status == Status.JOINING:
				_begin(1, int(p[1]))
		Packet.REJECT:
			_stop_later("host refused: %s" % str(p[1]))
		Packet.INPUTS:
			if status != Status.PLAYING or session == null:
				return
			_silent_ticks = 0
			var start: int = int(p[1])
			var codes: PackedInt64Array = p[2]
			session.add_remote_inputs(start, codes, int(p[3]), int(p[4]))
			_remote_ack = session.remote_confirmed
			_local_acked = maxi(_local_acked, int(p[5]))
		Packet.CHECKSUM:
			_remote_checksums[int(p[1])] = int(p[2])
			_compare_checksum(int(p[1]))


func _begin(local_index: int, delay: int) -> void:
	status = Status.PLAYING
	input_delay = delay
	_remote_ack = -1
	_local_acked = -1
	_silent_ticks = 0
	_local_checksums.clear()
	_remote_checksums.clear()
	desync_frame = -1
	status_text = "playing as P%d" % (local_index + 1)
	started.emit(local_index, delay)


func _compare_checksum(frame: int) -> void:
	if not _local_checksums.has(frame) or not _remote_checksums.has(frame):
		return
	if _local_checksums[frame] != _remote_checksums[frame] and desync_frame < 0:
		desync_frame = frame
		desynced.emit(frame)
	_local_checksums.erase(frame)
	_remote_checksums.erase(frame)


static var _fingerprint: int = 0

## A hash that's the same only on builds that play the same game: a short
## CPU-vs-CPU match from the arena's setup, played out, then hashed. Any
## change to the sim or the move data changes it.
static func game_fingerprint() -> int:
	if _fingerprint != 0:
		return _fingerprint
	var fighter: FighterData = load("res://data/fighters/greybox_fighter.tres") as FighterData
	var sim := CombatSim.new()
	sim.add_fighter(fighter, Match.PLAYER_SPAWN, 0)
	sim.add_fighter(fighter, Match.DUMMY_SPAWN, FixedMath.YAW_HALF)
	var bots: Array[OpponentBot] = [OpponentBot.new(0, 3), OpponentBot.new(1, 5)]
	for _t: int in 900:
		var inputs: Array[InputFrame] = [bots[0].next_input(sim), bots[1].next_input(sim)]
		sim.step(inputs)
	_fingerprint = sim.to_array().hash()
	if _fingerprint == 0:
		_fingerprint = 1
	return _fingerprint
