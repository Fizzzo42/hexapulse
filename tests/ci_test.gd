extends SceneTree
## Regression tests. Run: npm run test:godot
var fails := 0
var checks := 0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL ", msg)

func frames(n := 5) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func(): print("FAIL timeout"); quit(1))
	await run()
	print("CI TESTS: %d checks, %d failures" % [checks, fails])
	quit(1 if fails or checks == 0 else 0)

func run() -> void:
	var m = load("res://game/main.tscn").instantiate()
	root.add_child(m)
	await frames()
	var z := Vector2.ZERO
	check(m.state == m.State.MENU, "starts in menu")
	check(m.LEVELS.size() == 7, "seven levels")
	m._on_action("right", z)
	check(m.level_idx == 1, "menu steps right")
	m._on_action("left", z)
	m._on_action("left", z)
	check(not m.is_unlocked(m.level_idx), "last level locked")
	m._on_action("confirm", z)
	check(m.state == m.State.MENU, "locked level refuses start")
	m._on_action("right", z)
	m._on_action("options", z)
	check(m.state == m.State.OPTIONS, "options open")
	for i in m.N_STEPPABLE:
		m.opt_idx = i
		var before = m.opts.duplicate()
		m._on_action("left", z)
		check(m.opts != before, "option changes: " + m.OPTION_ITEMS[i])
		check(m._option_value(i) != "", "option has label")
		m._on_action("right", z)
	m.bests[0] = 12.0
	m.opt_idx = m.OPTION_ITEMS.find("RESET RECORDS")
	m._on_action("confirm", z)
	check(m.bests[0] == 12.0, "reset needs confirmation")
	m._on_action("confirm", z)
	check(m.bests[0] == 0.0, "reset confirmed")
	m.queue_redraw(); await frames(2)
	m._on_action("back", z)
	check(m.state == m.State.MENU, "options close")
	m._on_action("confirm", z)
	check(m.state == m.State.PLAY, "game starts")
	var th: float = m.theta
	var ev := InputEventAction.new(); ev.action = "rotate_left"; ev.pressed = true
	m._input(ev)
	await create_timer(0.2).timeout
	ev.pressed = false
	m._input(ev)
	check(not is_equal_approx(th, m.theta), "input rotates player")
	m.time = 5.0
	m._die()
	check(m.state == m.State.DEAD and m.bests[0] >= 5.0, "death records best")
	m._on_action("confirm", z)
	check(m.state == m.State.DEAD, "restart lock")
	m.dead_t = 10.0
	await frames(2)
	m._on_action("confirm", z)
	check(m.state == m.State.PLAY, "restart")
	m._on_action("back", z)
	check(m.state == m.State.MENU, "back to menu")
	check(m.fmt_time(61.5) == "61.50", "time format")
	m.set_process(false)
	for L in m.LEVELS.size():
		m.start_game(L)
		m.invincible = true
		for i in 600: m._sim(1.0 / 60.0)
		check(m.pattern_log.size() > 0, "patterns spawn on level %d" % L)
	for s in [Synth.make_start(), Synth.make_death(), Synth.make_chime(), Synth.make_unlock(), Synth.make_tick(), Synth.make_buzz()]:
		check(s.data.size() > 0, "sfx generated")
	var j = Synth.MusicJob.new(Synth.STYLES[Synth.STYLES.keys()[0]])
	while not j.run(100000): pass
	check(j.done(), "music synthesized")
	m.queue_free(); await frames(3)
