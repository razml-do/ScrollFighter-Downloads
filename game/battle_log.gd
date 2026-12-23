class_name BattleLog
extends RefCounted
## A recording of a match: the fighter setup plus both players' inputs every
## tick. The sim is deterministic, so this is enough to replay the whole match
## exactly (see BattleReport). Match settings changed between ticks (damage
## on/off) are recorded as notes and applied again on replay; other notes
## (CPU on/off, dummy settings) are only context for the report.
## A checksum of the sim state every CHECKSUM_INTERVAL ticks lets a replay
## confirm it hasn't drifted.
## Not part of the sim: it only reads it.

const VERSION: int = 1
const CHECKSUM_INTERVAL: int = 60
const DIR := "res://battle_logs"
## Exported builds can't write into res://: their logs go here instead.
const EXPORT_DIR := "user://battle_logs"
## Once a folder holds more than MAX_LOGS, the oldest are deleted until
## KEEP_LOGS are left (see prune).
const MAX_LOGS: int = 10
const KEEP_LOGS: int = 5

## One entry per fighter: {"data": resource path, "spawn": [x, y, z], "facing": yaw}.
var fighters: Array[Dictionary] = []
var start_damage_enabled: bool = true
## Inputs, run-length encoded: [count, p1 code, p2 code] (see encode_input).
var runs: Array[Array] = []
## [tick, name, value]: applies before the tick with that number is stepped.
var notes: Array[Array] = []
## [tick, hash of sim.to_array()] after that many ticks have been stepped.
var checksums: Array[Array] = []
var ticks: int = 0
## Where save() writes (chosen at begin()).
var path: String = ""


## Starts a recording of `sim`, which must not have been stepped yet.
func begin(sim: CombatSim, spawns: Array[Vector3i], facings: Array[int]) -> void:
	fighters.clear()
	for i: int in sim.fighters.size():
		var s: Vector3i = spawns[i]
		fighters.append({"data": sim.data_for(i).resource_path, "spawn": [s.x, s.y, s.z], "facing": facings[i]})
	start_damage_enabled = sim.damage_enabled
	var stamp: String = Time.get_datetime_string_from_system(false, true).replace(":", "").replace(" ", "_").replace("-", "")
	path = "%s/battle_%s.json" % [log_dir(), stamp]


## Where logs are written: battle_logs/ in the project, or in the user data
## folder for an exported build.
static func log_dir() -> String:
	return DIR if OS.has_feature("editor") else EXPORT_DIR


## Records the inputs just stepped; call right after sim.step(inputs).
func record(inputs: Array[InputFrame], sim: CombatSim) -> void:
	record_codes(encode_input(inputs[0]), encode_input(inputs[1]) if inputs.size() > 1 else 0, sim)


## Like record, from encoded inputs; `sim` is the state after the tick.
func record_codes(a: int, b: int, sim: CombatSim) -> void:
	if not runs.is_empty() and runs[-1][1] == a and runs[-1][2] == b:
		runs[-1][0] += 1
	else:
		runs.append([1, a, b])
	ticks += 1
	if sim.tick % CHECKSUM_INTERVAL == 0:
		checksums.append([sim.tick, sim.to_array().hash()])


## A setting that changed before tick `tick` is stepped.
func note(tick: int, name: String, value: Variant) -> void:
	notes.append([tick, name, value])


static func encode_input(input: InputFrame) -> int:
	if input == null:
		return 0
	return (input.buttons & 0xFF) | (int(input.moving) << 8) | (input.move_dir << 9)


static func decode_input(code: int) -> InputFrame:
	return InputFrame.new(((code >> 8) & 1) == 1, code >> 9, code & 0xFF)


## The inputs as one [p1, p2] code pair per tick.
func expanded_inputs() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for r: Array in runs:
		for _i: int in r[0]:
			out.append(Vector2i(r[1], r[2]))
	return out


## A fresh sim set up as this recording started.
func new_sim() -> CombatSim:
	var sim := CombatSim.new()
	for f: Dictionary in fighters:
		var s: Array = f["spawn"]
		sim.add_fighter(load(f["data"]) as FighterData, Vector3i(int(s[0]), int(s[1]), int(s[2])), int(f["facing"]))
	sim.damage_enabled = start_damage_enabled
	return sim


func to_dict() -> Dictionary:
	return {"version": VERSION, "fighters": fighters, "start_damage_enabled": start_damage_enabled,
			"ticks": ticks, "runs": runs, "notes": notes, "checksums": checksums}


## Writes the log to `path` (creating battle_logs/) and clears out old logs.
## Returns true on success.
func save() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("battle log: can't write %s" % path)
		return false
	file.store_string(JSON.stringify(to_dict()))
	file.close()
	print("battle log saved: %s" % ProjectSettings.globalize_path(path))
	prune(path.get_base_dir(), path.get_file())
	return true


## If `dir` holds more than MAX_LOGS logs, deletes the oldest (with their .txt
## reports) until KEEP_LOGS are left. `keep` is a file name never deleted.
## Only touches files named like our logs. Returns how many logs it deleted.
static func prune(dir: String, keep: String = "") -> int:
	var logs: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".json") and (f.begins_with("battle_") or f.begins_with("cpu_vs_cpu_")):
			logs.append(f)
	if logs.size() <= MAX_LOGS:
		return 0
	var stamps: Dictionary[String, String] = {}
	for f: String in logs:
		stamps[f] = _stamp_of(dir, f)
	logs.sort_custom(func(a: String, b: String) -> bool: return stamps[a] < stamps[b])
	logs.erase(keep)
	var spare: int = logs.size() - (KEEP_LOGS - (1 if stamps.has(keep) else 0))
	var deleted: int = 0
	for f: String in logs.slice(0, spare):
		var file_path: String = "%s/%s" % [dir, f]
		if DirAccess.remove_absolute(file_path) != OK:
			push_warning("battle log: can't delete %s" % file_path)
			continue
		deleted += 1
		var report_path: String = file_path.get_basename() + ".txt"
		if FileAccess.file_exists(report_path):
			DirAccess.remove_absolute(report_path)
	return deleted


## When a log was made, as sortable "YYYYMMDD_HHMMSS" local time. Matches have
## it in their name (git resets modified times); others use the modified time.
static func _stamp_of(dir: String, file_name: String) -> String:
	if file_name.begins_with("battle_"):
		return file_name.trim_prefix("battle_").left(15)
	var bias: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var modified: int = FileAccess.get_modified_time("%s/%s" % [dir, file_name]) + bias
	return Time.get_datetime_string_from_unix_time(modified, true).replace(":", "").replace(" ", "_").replace("-", "")


static func from_dict(d: Dictionary) -> BattleLog:
	var log := BattleLog.new()
	for f: Dictionary in d["fighters"]:
		log.fighters.append(f)
	log.start_damage_enabled = bool(d["start_damage_enabled"])
	log.ticks = int(d["ticks"])
	# JSON numbers come back as floats: back to ints.
	for r: Array in d["runs"]:
		log.runs.append([int(r[0]), int(r[1]), int(r[2])])
	for n: Array in d["notes"]:
		log.notes.append([int(n[0]), str(n[1]), n[2]])
	for c: Array in d["checksums"]:
		log.checksums.append([int(c[0]), int(c[1])])
	return log


static func load_file(file_path: String) -> BattleLog:
	var text: String = FileAccess.get_file_as_string(file_path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("battle log: can't parse %s" % file_path)
		return null
	var log := from_dict(parsed)
	log.path = file_path
	return log


## The newest log in battle_logs/, or "" if there is none.
static func latest_path() -> String:
	var files: PackedStringArray = DirAccess.get_files_at(DIR)
	var newest: String = ""
	for f: String in files:
		if f.begins_with("battle_") and f.ends_with(".json") and f > newest:
			newest = f
	return "%s/%s" % [DIR, newest] if newest != "" else ""
