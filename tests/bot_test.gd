## Headless test: godot --headless --path . -s tests/bot_test.gd
## Runs the debug autoplay bot for N runs at a fixed 120 Hz step and reports survival + which pattern killed it.
extends SceneTree

func _initialize() -> void:
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.autoplay = true
	var runs := 16
	var limit := 90.0
	var results := []
	var killers := {}
	for r in runs:
		seed(1000 + r)
		main.start_game()
		var t := 0.0
		while main.state == main.State.PLAY and t < limit:
			main._sim(1.0 / 120.0)
			t += 1.0 / 120.0
		results.append(snapped(main.time, 0.01))
		if main.state == main.State.DEAD:
			var near := []
			for w in main.walls:
				if w.d < 200:
					near.append(w)
			var k: String = main.pattern_log[max(0, main.pattern_log.size() - 3)] if main.pattern_log.size() > 0 else "?"
			killers[k] = killers.get(k, 0) + 1
			print("stuck=%d " % main.bot_stuck, "run %d died at %.2f, recent patterns %s" % [r, main.time, str(main.pattern_log.slice(-4))])
	print("SURVIVAL: ", results)
	print("killers(approx): ", killers)
	# side-blocking test: wall in lane 1 at player's radius, player in lane 0 moving right
	main.autoplay = false
	main.start_game()
	main.walls = [{"lane": 1, "d": 60.0, "t": 200.0}]
	main.last_end = 99999.0
	main.theta = 0.5 * main.LANE
	for i in 30:
		main._move_player(main.ROT_SPEED / 120.0)
	print("SIDE BLOCK: lane after pushing into wall = ", main.lane_of(main.theta), " theta/LANE=", main.theta / main.LANE, " hit=", main._player_hit())
	# frontal hit test
	main.walls = [{"lane": 0, "d": 400.0, "t": 40.0}]
	main.theta = 0.5 * main.LANE
	var tt := 0.0
	while main.state == main.State.PLAY and tt < 3.0:
		main.walls[0].d -= main.wall_speed() / 120.0 if main.walls.size() > 0 else 0.0
		if main._player_hit():
			main._die()
		tt += 1.0 / 120.0
	print("FRONT HIT: state=", main.state, " (2 = DEAD) after ", snapped(tt, 0.01), "s")
	quit()
