## Exact reachability check (perfect player): godot --headless --path . -s tests/feasibility.gd [-- levels=0,1 seeds=4 secs=100]
## Tracks the set of all angles reachable without dying, using the game's real collision rule
## (per-angle hexagon radius) and side-blocking. Empty set = an impossible situation.
## Checked at the level's real player speed and at a slower one (x0.85) for safety margin.
extends SceneTree

const NB := 240   # 40 bins per lane

func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.invincible = true
	var levels := []
	if args.has("levels"):
		for s in args.levels.split(","):
			levels.append(int(s))
	else:
		levels = range(main.LEVELS.size())
	var seeds := int(args.get("seeds", "4"))
	var secs := float(args.get("secs", "100"))
	var dt := 1.0 / 120.0
	var binw: float = TAU / NB
	var hb := PackedFloat32Array()
	for b in NB:
		hb.append(main.hex_r_at((b + 0.5) * binw))
	var total_fails := 0
	for L in levels:
		for factor in [1.0, 0.85]:
			var fails := 0
			var total := 0.0
			for r in seeds:
				seed(500 + r + 37 * L)
				main.start_game(L)
				var per_step: float = main.player_speed * factor * dt / binw
				var reach := PackedByteArray()
				reach.resize(NB)
				reach.fill(1)
				var acc := 0.0
				while main.time < secs:
					main._sim(dt)
					var blk := PackedByteArray()
					blk.resize(NB)
					for w in main.walls:
						if w.d > 100.0:
							break
						if w.d + w.t < 70.0:
							continue
						for b in range(w.lane * 40, w.lane * 40 + 40):
							if w.d <= hb[b] and hb[b] <= w.d + w.t:
								blk[b] = 1
					acc += per_step
					var moves := int(acc)
					acc -= moves
					for m in moves:
						var nr := reach.duplicate()
						for b in NB:
							if reach[b]:
								var l := (b + NB - 1) % NB
								var rr := (b + 1) % NB
								if not blk[l]: nr[l] = 1
								if not blk[rr]: nr[rr] = 1
						reach = nr
					var any := false
					for b in NB:
						if blk[b]:
							reach[b] = 0
						elif reach[b]:
							any = true
					if not any:
						fails += 1
						print("  %s x%.2f seed %d: IMPOSSIBLE at t=%.2f, patterns %s" % [main.lv.name, factor, r, main.time, str(main.pattern_log.slice(-3))])
						reach.fill(1)
				total += main.time
			if factor == 1.0:
				total_fails += fails
			print("%-16s player x%.2f: %d impossible situations in %.0f s" % [main.lv.name, factor, fails, total])
	print("FEASIBILITY TOTAL (real speed): ", total_fails)
	quit()
