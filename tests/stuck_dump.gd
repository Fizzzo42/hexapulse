extends SceneTree
func _initialize() -> void:
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.autoplay = true
	for r in [2, 3]:
		seed(1000 + r)
		main.start_game()
		main.bot_stuck = 0
		var dumped := false
		while main.state == main.State.PLAY and main.time < 90.0:
			main._sim(1.0 / 120.0)
			if main.bot_stuck > 0 and not dumped:
				dumped = true
				print("run %d STUCK at t=%.2f theta_lane=%.2f v=%.0f patterns=%s" % [r, main.time, main.theta / main.LANE, main.wall_speed(), str(main.pattern_log.slice(-5))])
				var ws = main.walls.duplicate()
				ws.sort_custom(func(a, b): return a.d < b.d)
				for w in ws:
					if w.d < 900:
						print("  lane %d  d=%.0f  t=%.0f   (arrive %.3fs, len %.3fs)" % [w.lane, w.d, w.t, (w.d - 80) / main.wall_speed(), w.t / main.wall_speed()])
		print("run %d end t=%.2f" % [r, main.time])
	quit()
