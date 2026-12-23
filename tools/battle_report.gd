class_name BattleReport
extends RefCounted
## Replays a BattleLog through the real sim and sums up how the fight went:
## how the players moved in neutral (toward / away from / around each other),
## at what distances, how each exchange was opened, which moves hit, were
## blocked or whiffed, every combo (length, damage, how it ended), knockdowns
## and what followed them. Also checks the replay against the log's checksums.
## Analysis only (floats are fine here): it never feeds anything back to a sim.

const S := FighterState.State
## Below this horizontal speed (mm per tick) a fighter counts as standing still.
const STILL_SPEED: float = 5.0
## Ticks after getting up in which a new combo counts as oki.
const OKI_WINDOW: int = 90
const DIST_BUCKETS: Array[float] = [1.5, 3.0, 5.0, 8.0]

var names: Array[String] = ["P1", "P2"]
## First tick whose checksum didn't match (-1 = replay matched the log).
var desync_tick: int = -1
var combos: Array[Dictionary] = []
var knockdowns: Array[Dictionary] = []
## Per player: move name -> {used, hit, blocked, whiff, grab, whiff_dist}.
var move_stats: Array[Dictionary] = [{}, {}]
var neutral_ticks: int = 0
## Per player: [still, toward, away, sideways] ticks in neutral.
var neutral_motion: Array[Array] = [[0, 0, 0, 0], [0, 0, 0, 0]]
## Per player: state name -> ticks in neutral.
var neutral_states: Array[Dictionary] = [{}, {}]
var dist_hist: Array[int] = [0, 0, 0, 0, 0]
var dist_sum: float = 0.0
var blocks: Array[int] = [0, 0]
## Per player: hits of their combo burst (breaking out of the opponent's combo).
var burst_hits: Array[int] = [0, 0]
## Per player: sidesteps done, attacks of the opponent's that missed while
## this player was sidestepping, and hits taken during a sidestep (caught).
var sidesteps: Array[int] = [0, 0]
var dodged: Array[int] = [0, 0]
var caught_sidestepping: Array[int] = [0, 0]
var cpu_ticks: int = 0
var ticks: int = 0
var final_wins: Array[int] = [0, 0]
var rounds: int = 1

var _sim: CombatSim
var _attempt: Array = [null, null]
## Where each player's last finished attack was started from (for throws,
## whose damage lands after the attack has turned into the throw).
var _last_from: Array[String] = ["?", "?"]
## [tick, text], sorted when rendered.
var _events: Array[Array] = []
var _combo: Array = [null, null]
var _kd: Array = [null, null]
var _cpu_on: bool = false


## Replays `log` and fills in the stats. Returns false if the replay drifted.
func run(log: BattleLog) -> bool:
	_sim = log.new_sim()
	var inputs: Array[Vector2i] = log.expanded_inputs()
	var notes: Dictionary = {}  # tick -> Array of [name, value]
	for n: Array in log.notes:
		if not notes.has(n[0]):
			notes[n[0]] = []
		notes[n[0]].append([n[1], n[2]])
	names[1] = "CPU" if _cpu_share(log) * 2 > log.ticks else "P2"
	var checks: Dictionary = {}
	for c: Array in log.checksums:
		checks[c[0]] = c[1]
	for code: Vector2i in inputs:
		for n: Array in notes.get(_sim.tick, []):
			_apply_note(n[0], n[1])
		var prev: CombatSim = _sim.clone()
		var frame: Array[InputFrame] = [BattleLog.decode_input(code.x), BattleLog.decode_input(code.y)]
		_sim.step(frame)
		ticks += 1
		if _cpu_on:
			cpu_ticks += 1
		if checks.has(_sim.tick) and checks[_sim.tick] != _sim.to_array().hash() and desync_tick < 0:
			desync_tick = _sim.tick
		_observe(prev, _sim)
	for i: int in 2:
		_finish_attempt(i)
	final_wins = _sim.wins.duplicate()
	rounds = _sim.round_number
	return desync_tick < 0


## Ticks of the log with the CPU playing P2, from its notes.
static func _cpu_share(log: BattleLog) -> int:
	var on: bool = false
	var since: int = 0
	var total: int = 0
	for n: Array in log.notes:
		if n[1] == "cpu":
			if on:
				total += int(n[0]) - since
			on = bool(n[2])
			since = int(n[0])
	if on:
		total += log.ticks - since
	return total


func _apply_note(name: String, value: Variant) -> void:
	match name:
		"damage":
			_sim.damage_enabled = bool(value)
		"cpu":
			_cpu_on = bool(value)
	_log_event("setting: %s = %s" % [name, str(value)])


func _observe(prev: CombatSim, cur: CombatSim) -> void:
	var t: int = cur.tick
	for i: int in 2:
		var o: int = 1 - i
		var pf: FighterState = prev.fighters[i]
		var cf: FighterState = cur.fighters[i]
		var po: FighterState = prev.fighters[o]
		var co: FighterState = cur.fighters[o]
		var dist: float = _dist(cf, co)
		var data: FighterData = cur.data_for(i)

		# Hits, blocks and throws first, against the attack that was already
		# going (a hit can't land on a move's first tick; on a trade the sim
		# clears the attacker's move the same tick).
		var bit: int = 1 << o
		var melee: bool = (cf.hit_mask & bit) != 0 and (pf.hit_mask & bit) == 0
		var bolt: String = _vanished_projectile(prev, cur, i)
		var label: String = "?"
		if pf.state == S.THROW or cf.state == S.THROW:
			var tm: MoveData = data.get_move(cf.move if cf.move != FighterState.NO_MOVE else pf.move)
			label = String(tm.move_name) if tm != null else "throw"
		elif bolt != "" and not melee:
			label = bolt
		elif _attempt[i] != null:
			label = _attempt[i]["move"]
		if pf.state == S.ATTACK and cf.state == S.THROW and _attempt[i] != null:
			_attempt[i]["outcome"] = "grab"
		var hit: bool = co.combo_hits > po.combo_hits or (co.combo_hits > 0 and co.combo_hits < po.combo_hits)
		if hit and po.state == S.SIDESTEP:
			caught_sidestepping[o] += 1
		if cf.state == S.SIDESTEP and pf.state != S.SIDESTEP:
			sidesteps[i] += 1
		if _attempt[i] != null and co.state == S.SIDESTEP:
			_attempt[i]["vs_sidestep"] = true
		if hit:
			if _attempt[i] != null and label == _attempt[i]["move"]:
				_attempt[i]["outcome"] = "hit"
			if label == String(data.burst.move_name):
				burst_hits[i] += 1  # Breaking out, not a combo of its own.
			else:
				if _combo[o] == null:
					_start_combo(i, o, label, prev, dist, t)
				_combo[o]["hits"] += 1
				_combo[o]["moves"].append(label)
		var block_start: bool = co.state == S.BLOCKSTUN and co.state_frame == 0 \
				and not (po.state == S.BLOCKSTUN and po.state_frame == 0)
		if block_start and po.state == S.THROWN:
			_log_event("%s breaks %s's throw" % [names[o], names[i]])
		elif block_start and pf.state != S.THROWN:
			blocks[o] += 1
			if _attempt[i] != null and label == _attempt[i]["move"]:
				_attempt[i]["outcome"] = "blocked"

		# Then attacks ending and starting.
		var started: bool = cf.state == S.ATTACK and (pf.state != S.ATTACK or pf.move != cf.move)
		if (pf.state == S.ATTACK and cf.state != S.ATTACK) or started:
			_finish_attempt(i)
		if started:
			var move: MoveData = data.get_move(cf.move)
			var from: String = S.keys()[pf.state] if pf.state != S.ATTACK else "string"
			_attempt[i] = {"move": String(move.move_name), "dist": dist, "from": from,
					"outcome": "whiff", "tick": t}

		# What happens to fighter o during a combo.
		if _combo[o] != null:
			var c: Dictionary = _combo[o]
			if (co.state == S.WALL_SPLAT or co.state == S.WALL_STAGGER) and po.state != co.state:
				c["wall"] = true
			var odata: FighterData = cur.data_for(o)
			if co.state == S.ATTACK and odata.get_move(co.move) == odata.burst and po.move != co.move:
				c["burst"] = true
				_log_event("%s bursts out of the combo" % names[o])
			if co.state == S.DOWN and po.state != S.DOWN and c["down"] == "":
				c["down"] = "hard" if co.hard_knockdown else "soft"
				c["down_dist"] = dist
		# Knockdowns and what the downed fighter does next.
		if co.state == S.DOWN and po.state != S.DOWN:
			_kd[o] = {"victim": o, "tick": t, "hard": co.hard_knockdown, "dist": dist,
					"wakeup": "", "oki": false, "up_tick": -1}
			knockdowns.append(_kd[o])
		if po.state == S.DOWN and co.state != S.DOWN and _kd[o] != null:
			var wake: String = S.keys()[co.state]
			if co.state == S.ROLL:
				wake = "TECH_ROLL" if co.roll_tech else "ROLL"
			elif co.state == S.ATTACK:
				wake = "GETUP_ATTACK"
			_kd[o]["wakeup"] = wake
			_kd[o]["up_tick"] = t
		if not cur.is_in_combo(o) and _combo[o] != null:
			_end_combo(o, po, co, dist, t)

	_observe_neutral(prev, cur)


## The move name of a projectile of fighter `owner` that was there last tick
## and is gone now (it hit, was blocked, clashed or expired), or "".
func _vanished_projectile(prev: CombatSim, cur: CombatSim, owner: int) -> String:
	var ids: Dictionary = {}
	for p: ProjectileState in cur.projectiles:
		ids[p.id] = true
	for p: ProjectileState in prev.projectiles:
		if p.owner == owner and not ids.has(p.id):
			var m: MoveData = cur.data_for(owner).get_move(p.move)
			return String(m.move_name) if m != null else "projectile"
	return ""


func _start_combo(attacker: int, victim: int, opener: String, prev: CombatSim, dist: float, t: int) -> void:
	var pv: FighterState = prev.fighters[victim]
	var victim_doing: String = S.keys()[pv.state]
	if pv.state == S.ATTACK:
		var m: MoveData = prev.data_for(victim).get_move(pv.move)
		var phase: String = "startup"
		if m != null and pv.state_frame > m.startup + m.active:
			phase = "recovery"
		elif m != null and pv.state_frame > m.startup:
			phase = "active"
		victim_doing = "%s (%s)" % [String(m.move_name) if m != null else "attack", phase]
	var from: String = _attempt[attacker]["from"] if _attempt[attacker] != null else _last_from[attacker]
	var oki: bool = false
	var kd: Variant = _kd[victim]
	if kd != null and kd["up_tick"] >= 0 and t - int(kd["up_tick"]) <= OKI_WINDOW:
		oki = true
		kd["oki"] = true
	_combo[victim] = {"attacker": attacker, "victim": victim, "tick": t, "opener": opener, "dist": dist,
			"from": from, "victim_doing": victim_doing, "hits": 0, "moves": [], "wall": false,
			"burst": false, "down": "", "down_dist": 0.0, "oki": oki, "damage": 0, "end": "", "end_dist": 0.0}


func _end_combo(victim: int, po: FighterState, co: FighterState, dist: float, t: int) -> void:
	var c: Dictionary = _combo[victim]
	c["damage"] = po.combo_damage
	c["opened"] = ["", "COUNTER", "PUNISH"][po.combo_opened]
	c["end"] = S.keys()[co.state]
	c["end_dist"] = dist
	c["length"] = t - int(c["tick"])
	combos.append(c)
	_combo[victim] = null
	var how: String = "burst" if c["burst"] else ("%s knockdown" % c["down"] if c["down"] != "" else "recovered on feet")
	_log_event("%s %scombo on %s: %d hits, %d dmg [%s] opened at %.1f m from %s vs %s%s%s -> %s"
			% [names[c["attacker"]], c["opened"] + " " if c["opened"] != "" else "", names[victim], c["hits"], c["damage"], ", ".join(c["moves"]),
			c["dist"], c["from"], c["victim_doing"], ", wall" if c["wall"] else "", ", OKI" if c["oki"] else "", how], int(c["tick"]))


func _finish_attempt(i: int) -> void:
	var a: Variant = _attempt[i]
	if a == null:
		return
	_attempt[i] = null
	_last_from[i] = a["from"]
	if a["outcome"] == "whiff" and a.get("vs_sidestep", false):
		dodged[1 - i] += 1
	var stats: Dictionary = move_stats[i]
	var name: String = a["move"]
	if not stats.has(name):
		stats[name] = {"used": 0, "hit": 0, "blocked": 0, "whiff": 0, "grab": 0, "whiff_dist": 0.0}
	var s: Dictionary = stats[name]
	s["used"] += 1
	s[a["outcome"]] += 1
	if a["outcome"] == "whiff":
		s["whiff_dist"] += a["dist"]


func _observe_neutral(prev: CombatSim, cur: CombatSim) -> void:
	if cur.round_end_timer > 0:
		return
	for i: int in 2:
		if cur.is_in_combo(i) or prev.is_in_combo(i):
			return
		var st: S = cur.fighters[i].state
		if st == S.KO or st == S.THROW or st == S.GETUP or st == S.ROLL:
			return
	neutral_ticks += 1
	var dist: float = _dist(cur.fighters[0], cur.fighters[1])
	dist_sum += dist
	var bucket: int = 0
	while bucket < DIST_BUCKETS.size() and dist >= DIST_BUCKETS[bucket]:
		bucket += 1
	dist_hist[bucket] += 1
	for i: int in 2:
		var pf: FighterState = prev.fighters[i]
		var cf: FighterState = cur.fighters[i]
		var of: FighterState = prev.fighters[1 - i]
		var v := Vector2(cf.pos.x - pf.pos.x, cf.pos.z - pf.pos.z)
		var d := Vector2(of.pos.x - pf.pos.x, of.pos.z - pf.pos.z)
		var kind: int = 0
		if v.length() >= STILL_SPEED and d.length() > 0.0:
			var c: float = v.normalized().dot(d.normalized())
			kind = 1 if c > 0.5 else (2 if c < -0.5 else 3)
		neutral_motion[i][kind] += 1
		var key: String = S.keys()[cf.state]
		neutral_states[i][key] = neutral_states[i].get(key, 0) + 1


## Horizontal distance in metres.
func _dist(a: FighterState, b: FighterState) -> float:
	return Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length() / 1000.0


func _log_event(text: String, tick: int = -1) -> void:
	var t: int = _sim.tick if tick < 0 else tick
	_events.append([t, text])


## The events in tick order, as text lines.
func timeline() -> PackedStringArray:
	var sorted: Array[Array] = _events.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: PackedStringArray = []
	for e: Array in sorted:
		out.append("%s  %s" % [_time(e[0]), e[1]])
	return out


static func _time(t: int) -> String:
	return "%d:%05.2f" % [t / 3600, fmod(t / 60.0, 60.0)]


static func _pct(n: int, total: int) -> String:
	return "%3d%%" % roundi(100.0 * n / maxi(1, total))


## The report as text.
func text() -> String:
	var out: PackedStringArray = []
	out.append("=== Battle report ===")
	out.append("Length %s (%d ticks), %d rounds, wins %s %d - %d %s. CPU on %s of the time.%s"
			% [_time(ticks), ticks, rounds, names[0], final_wins[0], final_wins[1], names[1], _pct(cpu_ticks, ticks),
			"" if desync_tick < 0 else "  WARNING: replay drifted from the log at tick %d." % desync_tick])
	out.append("")
	out.append("--- Neutral (nobody in a combo): %s, %s of the fight ---" % [_time(neutral_ticks), _pct(neutral_ticks, ticks)])
	out.append("Average distance %.1f m. Distance: <1.5 m %s | 1.5-3 %s | 3-5 %s | 5-8 %s | >8 %s"
			% [dist_sum / maxi(1, neutral_ticks), _pct(dist_hist[0], neutral_ticks), _pct(dist_hist[1], neutral_ticks),
			_pct(dist_hist[2], neutral_ticks), _pct(dist_hist[3], neutral_ticks), _pct(dist_hist[4], neutral_ticks)])
	for i: int in 2:
		var m: Array = neutral_motion[i]
		out.append("%s moves: still %s, toward %s, away %s, sideways %s" % [names[i], _pct(m[0], neutral_ticks),
				_pct(m[1], neutral_ticks), _pct(m[2], neutral_ticks), _pct(m[3], neutral_ticks)])
		var states: Array = neutral_states[i].keys()
		states.sort_custom(func(a: String, b: String) -> bool: return neutral_states[i][a] > neutral_states[i][b])
		var parts: PackedStringArray = []
		for s: String in states:
			parts.append("%s %s" % [s.to_lower(), _pct(neutral_states[i][s], neutral_ticks).strip_edges()])
		out.append("    states: %s" % ", ".join(parts))
	for i: int in 2:
		out.append("%s sidestepped %d times: made %d attacks miss, hit out of one %d times"
				% [names[i], sidesteps[i], dodged[i], caught_sidestepping[i]])
	out.append("")
	out.append("--- Openers (first hit of each combo) ---")
	for i: int in 2:
		var mine: Array = combos.filter(func(c: Dictionary) -> bool: return c["attacker"] == i)
		var by_move: Dictionary = {}
		var by_victim: Dictionary = {}
		var punishes: int = 0
		var dist_total: float = 0.0
		for c: Dictionary in mine:
			by_move[c["opener"]] = by_move.get(c["opener"], 0) + 1
			var vd: String = c["victim_doing"]
			var vkey: String = "recovery" if vd.ends_with("(recovery)") else ("attacking" if vd.contains("(") else vd.to_lower())
			by_victim[vkey] = by_victim.get(vkey, 0) + 1
			if vd.ends_with("(recovery)"):
				punishes += 1
			dist_total += c["dist"]
		out.append("%s opened %d combos (avg %.1f m): %s" % [names[i], mine.size(), dist_total / maxi(1, mine.size()), _counts(by_move)])
		out.append("    opponent was: %s" % _counts(by_victim))
	out.append("")
	out.append("--- Moves (used: hit / blocked / whiffed / grabbed, avg whiff distance) ---")
	for i: int in 2:
		out.append("%s:" % names[i])
		var stats: Dictionary = move_stats[i]
		var keys: Array = stats.keys()
		keys.sort_custom(func(a: String, b: String) -> bool: return stats[a]["used"] > stats[b]["used"])
		for k: String in keys:
			var s: Dictionary = stats[k]
			out.append("    %-16s %3d: %3d / %3d / %3d / %2d%s" % [k, s["used"], s["hit"], s["blocked"], s["whiff"], s["grab"],
					"   whiffs at %.1f m" % (s["whiff_dist"] / s["whiff"]) if s["whiff"] > 0 else ""])
		out.append("    blocked %d hits; burst hits %d" % [blocks[i], burst_hits[i]])
	out.append("")
	out.append("--- Combos ---")
	for i: int in 2:
		var mine: Array = combos.filter(func(c: Dictionary) -> bool: return c["attacker"] == i)
		if mine.is_empty():
			out.append("%s: none" % names[i])
			continue
		var hits: int = 0
		var dmg: int = 0
		var best: Dictionary = mine[0]
		var ends: Dictionary = {}
		var walls: int = 0
		var oki: int = 0
		var opened: Dictionary = {"COUNTER": 0, "PUNISH": 0}
		for c: Dictionary in mine:
			if c["opened"] != "":
				opened[c["opened"]] += 1
			hits += c["hits"]
			dmg += c["damage"]
			if c["damage"] > best["damage"]:
				best = c
			var how: String = "burst" if c["burst"] else ("%s knockdown" % c["down"] if c["down"] != "" else "on feet")
			ends[how] = ends.get(how, 0) + 1
			walls += int(c["wall"])
			oki += int(c["oki"])
		out.append("%s: %d combos, avg %.1f hits / %.0f dmg; %d counters, %d punishes; %d reached a wall; %d were oki. Ended: %s"
				% [names[i], mine.size(), float(hits) / mine.size(), float(dmg) / mine.size(), opened["COUNTER"],
				opened["PUNISH"], walls, oki, _counts(ends)])
		out.append("    best: %d hits, %d dmg [%s]" % [best["hits"], best["damage"], ", ".join(best["moves"])])
	out.append("")
	out.append("--- Knockdowns (wake-up choice; hit again on wake-up = oki) ---")
	for i: int in 2:
		var mine: Array = knockdowns.filter(func(k: Dictionary) -> bool: return k["victim"] == i)
		var wakes: Dictionary = {}
		var okis: int = 0
		for k: Dictionary in mine:
			var w: String = k["wakeup"] if k["wakeup"] != "" else "(round ended)"
			wakes[w.to_lower()] = wakes.get(w.to_lower(), 0) + 1
			okis += int(k["oki"])
		out.append("%s knocked down %d times; woke up: %s; hit on wake-up %d" % [names[i], mine.size(), _counts(wakes), okis])
	out.append("")
	out.append("--- Timeline ---")
	out.append_array(timeline())
	return "\n".join(out)


static func _counts(d: Dictionary) -> String:
	var keys: Array = d.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return d[a] > d[b])
	var parts: PackedStringArray = []
	for k: Variant in keys:
		parts.append("%s %d" % [str(k), d[k]])
	return ", ".join(parts) if not parts.is_empty() else "-"
