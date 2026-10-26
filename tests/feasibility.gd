## Exact reachability check (perfect player): godot --headless --path . -s tests/feasibility.gd
## Tracks the set of all angles reachable without dying, using the game's real collision rule
## (per-angle hexagon radius) and side-blocking. Empty set = an impossible situation.
extends SceneTree

const NB := 240   # 40 bins per lane

func _initialize() -> void:
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.invincible = true
	var dt := 1.0 / 120.0
	var binw: float = TAU / NB
	var hb := PackedFloat32Array()
	var lb := PackedInt32Array()
	for b in NB:
		var a := (b + 0.5) * binw
		hb.append(main.hex_r_at(a))
		lb.append(main.lane_of(a))
	for factor in [1.0, 0.8]:
		var per_step: float = main.ROT_SPEED * factor * dt / binw
		var fails := 0
		var total := 0.0
		for r in 6:
			seed(500 + r)
			main.start_game()
			var reach := PackedByteArray()
			reach.resize(NB)
			reach.fill(1)
			var acc := 0.0
			while main.time < 100.0:
				main._sim(dt)
				# blocked bins at this instant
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
					print("  speed x%.1f seed %d: IMPOSSIBLE at t=%.2f, patterns %s" % [factor, r, main.time, str(main.pattern_log.slice(-3))])
					reach.fill(1)
			total += main.time
		print("player speed x%.1f: %d impossible situations in %.0f s of play" % [factor, fails, total])
	quit()
