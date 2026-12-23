extends SceneTree
## Plays the CPU (OpponentBot) against itself headless, saves the battle log
## and prints its BattleReport. For checking balance changes without a human.
## Run: <godot_console> --headless --path . --script res://tools/cpu_vs_cpu.gd [-- <seconds> <seed1> <seed2>]
## Defaults: 120 s, seeds 7 and 3. The log goes to battle_logs/cpu_vs_cpu_<seed1>_<seed2>.json.


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var seconds: int = int(args[0]) if args.size() > 0 else 120
	var seed_a: int = int(args[1]) if args.size() > 1 else 7
	var seed_b: int = int(args[2]) if args.size() > 2 else 3
	var data: FighterData = load("res://data/fighters/greybox_fighter.tres") as FighterData
	var sim := CombatSim.new()
	var spawns: Array[Vector3i] = [Match.PLAYER_SPAWN, Match.DUMMY_SPAWN]
	var facings: Array[int] = [0, FixedMath.YAW_HALF]
	for i: int in 2:
		sim.add_fighter(data, spawns[i], facings[i])
	var log := BattleLog.new()
	log.begin(sim, spawns, facings)
	log.path = "%s/cpu_vs_cpu_%d_%d.json" % [BattleLog.DIR, seed_a, seed_b]
	log.note(0, "cpu", true)
	var bots: Array[OpponentBot] = [OpponentBot.new(0, seed_a), OpponentBot.new(1, seed_b)]
	for _t: int in seconds * Match.TICK_RATE:
		var inputs: Array[InputFrame] = [bots[0].next_input(sim), bots[1].next_input(sim)]
		sim.step(inputs)
		log.record(inputs, sim)
	log.save()
	var report := BattleReport.new()
	var ok: bool = report.run(log)
	print("Log: %s\n%s" % [log.path, report.text()])
	quit(0 if ok else 1)
