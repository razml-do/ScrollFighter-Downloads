extends SceneTree
## Replays a battle log and prints a BattleReport (also saved next to the log
## as .txt). With no argument, the newest log in battle_logs/.
## Run: <godot_console> --headless --path . --script res://tools/analyze_battle.gd [-- res://battle_logs/<file>.json]
## Exit code 0 = report written, 1 = no log / unreadable / the replay drifted.


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var path: String = args[0] if not args.is_empty() else BattleLog.latest_path()
	if path == "":
		printerr("No battle logs in %s" % BattleLog.DIR)
		quit(1)
		return
	var log: BattleLog = BattleLog.load_file(path)
	if log == null:
		quit(1)
		return
	var report := BattleReport.new()
	var ok: bool = report.run(log)
	var text: String = "Log: %s\n%s" % [path, report.text()]
	print(text)
	var out := FileAccess.open(path.get_basename() + ".txt", FileAccess.WRITE)
	if out != null:
		out.store_string(text)
	quit(0 if ok else 1)
