## Headless test: godot --headless --path . -s tests/flame_test.gd
## Pool selection by context, no repeats within a pool cycle, bags persist across restarts, every line has audio.
extends SceneTree

func _initialize() -> void:
	var ok := true
	# every referenced ogg exists and loads
	var n := 0
	for pool in VoiceLines.POOLS:
		for e in VoiceLines.POOLS[pool]:
			n += 1
			if not ResourceLoader.exists(e[1]):
				print("missing ", e[1]); ok = false
	print("lines ", n, " pools ", VoiceLines.POOLS.size())
	var f := Flamer.new()
	root.add_child(f)
	f.setup(7)
	var base := {"time": 15.0, "level": 0, "record": false, "near": false, "hyper": false, "final": false}
	var cases := [
		[{"record": true, "time": 22.0}, ["record"]],
		[{"near": true, "time": 28.6}, ["near"]],
		[{"time": 1.2}, ["quick", "general"]],
		[{"time": 50.0}, ["long", "general"]],
		[{"time": 25.0, "hyper": true, "level": 4}, ["hyper", "general"]],
		[{"time": 25.0, "final": true, "level": 6}, ["singularity", "hyper", "general"]],
		[{"time": 6.0}, ["early", "general"]],
	]
	for c in cases:
		var ctx := base.duplicate(); ctx.merge(c[0], true)
		var seen := {}
		for i in 200:
			seen[f.choose_pool(ctx)] = true
		var good: bool = seen.has(c[1][0])
		for k in seen:
			good = good and k in c[1]
		print(c[0], " -> ", seen.keys(), " ", "ok" if good else "BAD")
		ok = ok and good
	# streak: every 3rd death from the 6th on
	f.streak = 5
	var sctx := base.duplicate()
	f.on_death(sctx, true)
	print("streak 6 pool: ", f.line_pool)
	ok = ok and f.line_pool == "streak"
	# no repeats inside one cycle of a pool, and the cycle covers all lines
	for pool in ["general", "quick"]:
		var size: int = VoiceLines.POOLS[pool].size()
		f.bags[pool] = []; f._refill(pool)
		var got := {}
		for i in size:
			got[f._take(pool)] = true
		var last: int = f.last_line[pool]
		var first_next := f._take(pool)
		print(pool, ": ", size, " draws, ", got.size(), " unique; next cycle starts with a different line: ", first_next != last)
		ok = ok and got.size() == size and first_next != last
	# persistence: bag order + level deaths survive a save/load into a fresh Flamer
	f.level_deaths[2] = 37
	var cfg := ConfigFile.new()
	f.save_to(cfg)
	var g := Flamer.new(); root.add_child(g); g.setup(7)
	g.load_from(cfg)
	var same: bool = g.bags["general"] == f.bags["general"] and g.level_deaths[2] == 37
	# corrupted bag gets rebuilt
	cfg.set_value("flame", "bag_quick", [0, 0, 999])
	g.load_from(cfg)
	same = same and g.bags["quick"].size() == VoiceLines.POOLS["quick"].size()
	print("persistence ", same)
	ok = ok and same
	# flaming off: no text, deaths still counted
	var d0: int = f.level_deaths[0]
	f.on_death(base, false)
	ok = ok and f.line_text == "" and f.level_deaths[0] == d0 + 1
	print("FLAME TEST ", "PASS" if ok else "FAIL")
	quit()
