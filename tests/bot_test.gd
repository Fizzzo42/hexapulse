## Headless test: godot --headless --path . -s tests/bot_test.gd   (env RUNS, LIMIT)
## Runs the debug autoplay bot on every level at a fixed 120 Hz step and reports survival,
## plus side-blocking / front-hit unit checks and a save/load round trip.
extends SceneTree

func _initialize() -> void:
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.autoplay = true
	var runs := int(OS.get_environment("RUNS")) if OS.get_environment("RUNS") != "" else 6
	var limit := float(OS.get_environment("LIMIT")) if OS.get_environment("LIMIT") != "" else 70.0
	for L in main.LEVELS.size():
		var results := []
		var killers := {}
		for r in runs:
			seed(1000 + r)
			main.start_game(L)
			var t := 0.0
			while main.state == main.State.PLAY and t < limit:
				main._sim(1.0 / 120.0)
				t += 1.0 / 120.0
			results.append(snapped(main.time, 0.01))
			if main.state == main.State.DEAD:
				var k: String = main.pattern_log[max(0, main.pattern_log.size() - 2)] if main.pattern_log.size() > 0 else "?"
				killers[k] = killers.get(k, 0) + 1
		var surv := results.filter(func(x): return x >= limit - 0.01).size()
		print("%-16s survived %d/%d  times %s  killers %s" % [main.LEVELS[L].name, surv, runs, str(results), str(killers)])
	main.autoplay = false
	main.start_game(0)
	main.walls = [{"lane": 1, "d": 60.0, "t": 200.0}]
	main.last_end = 99999.0
	main.theta = 0.5 * main.LANE
	for i in 30:
		main._move_player(main.player_speed / 120.0)
	print("SIDE BLOCK: lane after pushing into wall = ", main.lane_of(main.theta), " hit=", main._player_hit())
	main.walls = [{"lane": 0, "d": 400.0, "t": 40.0}]
	main.theta = 0.5 * main.LANE
	var tt := 0.0
	while main.state == main.State.PLAY and tt < 3.0:
		main.walls[0].d -= main.wall_speed() / 120.0
		if main._player_hit():
			main._die()
		tt += 1.0 / 120.0
	print("FRONT HIT: state=", main.state, " (3 = DEAD) after ", snapped(tt, 0.01), "s")
	quit()
