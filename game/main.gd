## HEXAPULSE: an original minimalist reflex game. One scene, everything drawn in _draw().
extends Node2D

const SIDES := 6
const LANE := TAU / SIDES
const HEX_R := 58.0           # centre hexagon (vertex radius)
const PLAYER_R := 80.0        # player orbit (circle radius)
const SPAWN_D := 1250.0       # walls spawn this far out (vertex radius)
const RESTART_LOCK := 0.12    # seconds after death before a restart key counts
const UNLOCK_TIME := 60.0     # survive this long on a level to unlock the next tier
const SAVE_PATH := "user://hexapulse.cfg"
const MILESTONES := [[0.0, "POINT"], [10.0, "LINE"], [20.0, "TRIANGLE"], [30.0, "SQUARE"], [45.0, "PENTAGON"], [60.0, "HEXAGON"]]

## Level table. Pattern timings are multiplied by tsc and given in seconds, the player turns at
## `player` rad/s, so the "effort margin" tsc*player/9.6 stays ~1.0 (tested by tests/feasibility.gd)
## while harder levels get faster walls (less reading time), faster/more erratic rotation,
## shorter gaps and nastier pattern pools.
const LEVELS := [
	{"name": "PULSE", "diff": "HARD", "style": "pulse", "hue": 0.62, "sat": 0.85, "drift": 0.004,
		"wall": 600.0, "player": 9.6, "tsc": 1.00, "gap": 0.50, "rot0": 1.5, "rot_gain": 0.022,
		"rev": [4, 12], "spin": 0.25, "early": [0, 6, 2, 5, 0, 6], "early_t": 6.0,
		"pool": [0, 1, 2, 3, 4, 5, 6, 7, 0, 3], "pulse": 1.0, "swap": 2, "zoom": 1.0, "unlock": -1},
	{"name": "SURGE", "diff": "HARDER", "style": "surge", "hue": 0.02, "sat": 0.85, "drift": 0.005,
		"wall": 700.0, "player": 10.2, "tsc": 0.92, "gap": 0.44, "rot0": 1.9, "rot_gain": 0.024,
		"rev": [4, 10], "spin": 0.25, "early": [0, 6, 2, 5, 4], "early_t": 4.0,
		"pool": [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 3], "pulse": 1.1, "swap": 2, "zoom": 0.97, "unlock": -1},
	{"name": "OVERDRIVE", "diff": "HARDEST", "style": "overdrive", "hue": 0.33, "sat": 0.85, "drift": 0.006,
		"wall": 800.0, "player": 10.8, "tsc": 0.86, "gap": 0.40, "rot0": 2.3, "rot_gain": 0.026,
		"rev": [3, 9], "spin": 0.30, "early": [6, 2, 4, 10], "early_t": 3.0,
		"pool": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 3, 9], "pulse": 1.2, "swap": 2, "zoom": 0.94, "unlock": -1},
	{"name": "HYPER PULSE", "diff": "HYPER HARD", "style": "hyper_pulse", "hue": 0.80, "sat": 0.9, "drift": 0.02,
		"wall": 820.0, "player": 11.2, "tsc": 0.88, "gap": 0.40, "rot0": 2.6, "rot_gain": 0.026,
		"rev": [3, 8], "spin": 0.30, "early": [], "early_t": 0.0,
		"pool": [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 3], "pulse": 1.35, "swap": 1, "zoom": 0.94, "unlock": 0},
	{"name": "HYPER SURGE", "diff": "HYPER HARDER", "style": "hyper_surge", "hue": 0.95, "sat": 0.9, "drift": 0.025,
		"wall": 900.0, "player": 11.8, "tsc": 0.84, "gap": 0.36, "rot0": 3.0, "rot_gain": 0.028,
		"rev": [2, 8], "spin": 0.30, "early": [], "early_t": 0.0,
		"pool": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 3], "pulse": 1.4, "swap": 1, "zoom": 0.92, "unlock": 1},
	{"name": "HYPER OVERDRIVE", "diff": "HYPER HARDEST", "style": "hyper_overdrive", "hue": 0.14, "sat": 0.9, "drift": 0.03,
		"wall": 980.0, "player": 12.4, "tsc": 0.80, "gap": 0.34, "rot0": 3.4, "rot_gain": 0.030,
		"rev": [2, 7], "spin": 0.35, "early": [], "early_t": 0.0,
		"pool": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 3, 9, 8], "pulse": 1.5, "swap": 1, "zoom": 0.90, "unlock": 2},
	{"name": "SINGULARITY", "diff": "BEYOND", "style": "singularity", "hue": 0.0, "sat": 0.0, "drift": 0.0,
		"wall": 1060.0, "player": 13.0, "tsc": 0.76, "gap": 0.32, "rot0": 3.8, "rot_gain": 0.030,
		"rev": [2, 6], "spin": 0.40, "early": [], "early_t": 0.0,
		"pool": [1, 2, 3, 4, 5, 7, 8, 9, 10, 3, 9, 9, 8], "pulse": 1.6, "swap": 1, "zoom": 0.88, "unlock": 5},
]
const OPTION_ITEMS := ["MASTER VOLUME", "MUSIC VOLUME", "SFX VOLUME", "VOICE VOLUME", "FLAMING", "MUTE", "SCREEN PULSE", "FLASHES", "RESET RECORDS", "BACK"]
const VOLUME_KEYS := {"MASTER VOLUME": "master", "MUSIC VOLUME": "music", "SFX VOLUME": "sfx", "VOICE VOLUME": "voice"}
const N_VOLUMES := 4      # first rows of OPTION_ITEMS are volume bars
const N_STEPPABLE := 8    # rows that react to left/right
const PULSE_NAMES := ["FULL", "REDUCED", "OFF"]

enum State { MENU, OPTIONS, PLAY, DEAD }

@export var autoplay := false     # debug bot (F1 in debug builds)
@export var invincible := false   # debug (F2 in debug builds)

var state := State.MENU
var lv: Dictionary = LEVELS[0]    # level being played / selected
var play_idx := 0
var walls: Array = []             # {lane:int, d:float, t:float}
var last_end := 0.0
var theta := -PI / 2.0            # player angle in field space
var time := 0.0
var bests: Array = []             # best time per level
var new_record := false
var unlocked_msg := ""            # "HYPER PULSE UNLOCKED"
var unlocked_t := 0.0
var unlock_all_debug := false     # F3 in debug builds, never saved
var speed_mult := 1.0
var player_speed := 9.6
var last_pattern := -1
var pattern_log: Array = []       # names of spawned patterns (for tests)

# world / camera
var rot := 0.0
var rot_speed := 1.5
var rot_dir := 1.0
var next_reverse := 4.0
var spin_burst := 0.0
var tilt := 0.82
var tilt_phase := 0.0
var zoom := 1.0
var intro := 0.0
var pulse := 0.0
var flash := 0.0
var hue := 0.62
var shade_swap := false
var invert := false
var dead_t := 0.0
var milestone_idx := 0
var milestone_flash := 0.0
var clock := 0.0
var shake := 0.0

# menu / options
var level_idx := 0
var menu_rot := 0.0
var menu_rot_target := 0.0
var opt_idx := 0
var reset_armed := false
const OPTS_DEFAULT := {"master": 8, "music": 7, "sfx": 8, "voice": 9, "flaming": true, "mute": false, "pulse": 0, "flashes": true}
const SAVE_VERSION := 3   # 1/none = v2.0 (silent web audio), 2 = v2.1, 3 = v2.2 (voice lines)
var opts := OPTS_DEFAULT.duplicate()

# input
var held_left := false
var held_right := false
var last_dir := 0
var touches := {}

# audio
var music: AudioStreamPlayer
var sfx_start: AudioStreamPlayer
var sfx_death: AudioStreamPlayer
var sfx_chime: AudioStreamPlayer
var sfx_tick: AudioStreamPlayer
var sfx_buzz: AudioStreamPlayer
var sfx_unlock: AudioStreamPlayer
var audio_started := false
var music_clock := 0.0
var last_beat := -1
var tracks := {}                  # style -> AudioStreamWAV
var jobs := {}                    # style -> Synth.MusicJob
var playing_style := ""
var beat_len := 60.0 / 140.0
var bus_music := 0
var bus_sfx := 0

var font: FontVariation
var flamer: Flamer
var flame_t := 0.0                # time since the current line appeared
var font_thin: Font


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	font_thin = ThemeDB.fallback_font
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.0
	font.spacing_glyph = 2
	bus_music = _make_bus("Music")
	bus_sfx = _make_bus("SFX")
	music = _player(null, -4.0, "Music")
	sfx_start = _player(Synth.make_start(), -6.0)
	sfx_death = _player(Synth.make_death(), -2.0)
	sfx_chime = _player(Synth.make_chime(), -6.0)
	sfx_tick = _player(Synth.make_tick(), -8.0)
	sfx_buzz = _player(Synth.make_buzz(), -8.0)
	sfx_unlock = _player(Synth.make_unlock(), -5.0)
	print("HEXAPULSE sfx synthesized in %d ms" % (Time.get_ticks_msec() - t0))
	bests.resize(LEVELS.size())
	bests.fill(0.0)
	flamer = Flamer.new()
	flamer.name = "Flamer"
	add_child(flamer)
	flamer.setup(LEVELS.size())
	_load()
	flamer.prefetch_all_pools()
	_apply_volume()
	_set_level(level_idx)
	if OS.get_name() != "Web":
		_start_audio()


## Buses come from default_bus_layout.tres. Never add them at runtime on the web: in Godot's
## Web Audio "sample" playback mode a runtime add_bus() silences the whole mix (the v2.0 bug).
func _make_bus(bus_name: String) -> int:
	var i := AudioServer.get_bus_index(bus_name)
	if i == -1 and OS.get_name() == "Web":
		push_warning("audio bus %s missing from the layout; using Master" % bus_name)
		return 0
	if i == -1:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	return i


func _player(stream: AudioStream, db: float, bus := "SFX") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	p.bus = bus if AudioServer.get_bus_index(bus) != -1 else &"Master"
	add_child(p)
	return p


func _sfx(p: AudioStreamPlayer) -> void:
	if audio_started:
		p.play()


func _start_audio() -> void:
	if audio_started:
		return
	audio_started = true
	if music.stream:
		music.play()


func _apply_volume() -> void:
	var m: float = 0.0 if opts.mute else opts.master / 10.0
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(m, 0.0001)))
	AudioServer.set_bus_mute(0, m <= 0.0)
	AudioServer.set_bus_volume_db(bus_music, linear_to_db(maxf(opts.music / 10.0, 0.0001)))
	AudioServer.set_bus_mute(bus_music, opts.music <= 0)
	AudioServer.set_bus_volume_db(bus_sfx, linear_to_db(maxf(opts.sfx / 10.0, 0.0001)))
	AudioServer.set_bus_mute(bus_sfx, opts.sfx <= 0)
	var bv := AudioServer.get_bus_index("Voice")
	if bv != -1:
		AudioServer.set_bus_volume_db(bv, linear_to_db(maxf(opts.voice / 10.0, 0.0001)))
		AudioServer.set_bus_mute(bv, opts.voice <= 0)


# ---------------------------------------------------------------- persistence

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for i in LEVELS.size():
		bests[i] = float(cfg.get_value("best", LEVELS[i].name, 0.0))
	for k in opts.keys():
		opts[k] = cfg.get_value("options", k, opts[k])
	# Saves from v2.0 (no version key) were written while web audio was silent, so players may have
	# muted or turned volumes down trying to fix it: restore the audio options once.
	if int(cfg.get_value("state", "version", 1)) < 2:
		for k in ["master", "music", "sfx", "voice", "mute"]:
			opts[k] = OPTS_DEFAULT[k]
	for k in ["master", "music", "sfx", "voice"]:
		opts[k] = clampi(int(opts[k]) if (opts[k] is int or opts[k] is float) else OPTS_DEFAULT[k], 0, 10)
	opts.mute = opts.mute == true
	opts.flaming = opts.flaming != false
	opts.pulse = clampi(int(opts.pulse) if (opts.pulse is int or opts.pulse is float) else 0, 0, 2)
	opts.flashes = opts.flashes != false
	flamer.load_from(cfg)
	level_idx = clampi(int(cfg.get_value("state", "level", 0)), 0, LEVELS.size() - 1)
	if not is_unlocked(level_idx):
		level_idx = 0


func _save() -> void:
	var cfg := ConfigFile.new()
	for i in LEVELS.size():
		cfg.set_value("best", LEVELS[i].name, bests[i])
	for k in opts.keys():
		cfg.set_value("options", k, opts[k])
	cfg.set_value("state", "level", level_idx)
	cfg.set_value("state", "version", SAVE_VERSION)
	flamer.save_to(cfg)
	cfg.save(SAVE_PATH)


func is_unlocked(i: int) -> bool:
	var u: int = LEVELS[i].unlock
	return unlock_all_debug or u < 0 or bests[u] >= UNLOCK_TIME


# ---------------------------------------------------------------- music

func _set_level(i: int) -> void:
	level_idx = i
	lv = LEVELS[i]
	hue = lv.hue


## Builds the wanted track first (time-sliced), then the others while not playing.
func _pump_music(_delta: float) -> void:
	var want: String = lv.style
	if not tracks.has(want):
		_build(want, 6000 if state == State.PLAY else 9000)
	elif state != State.PLAY:
		for L in LEVELS:
			if not tracks.has(L.style):
				_build(L.style, 4000)
				break
	if tracks.has(want) and playing_style != want:
		playing_style = want
		music.stream = tracks[want]
		beat_len = 60.0 / float(Synth.STYLES[want].bpm)
		music_clock = 0.0
		if audio_started:
			music.play()


func _build(style: String, budget: int) -> void:
	if not jobs.has(style):
		jobs[style] = Synth.MusicJob.new(Synth.STYLES[style])
	if jobs[style].run(budget):
		tracks[style] = jobs[style].wav
		jobs.erase(style)


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	var pressed_action := ""
	var tap_pos := Vector2.ZERO
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position.x
			pressed_action = "tap"
			tap_pos = event.position
			var half := get_viewport_rect().size.x * 0.5
			last_dir = -1 if event.position.x < half else 1
		else:
			touches.erase(event.index)
	elif event is InputEventScreenDrag:
		touches[event.index] = event.position.x
	elif event is InputEventKey and event.echo:
		return
	elif event.is_action("rotate_left"):
		held_left = event.is_pressed()
		if held_left:
			last_dir = -1
			pressed_action = "left"
	elif event.is_action("rotate_right"):
		held_right = event.is_pressed()
		if held_right:
			last_dir = 1
			pressed_action = "right"
	elif event.is_action_pressed("confirm"):
		pressed_action = "confirm"
	elif event.is_action_pressed("back"):
		pressed_action = "back"
	elif event.is_action_pressed("menu_up"):
		pressed_action = "up"
	elif event.is_action_pressed("menu_down"):
		pressed_action = "down"
	elif event.is_action_pressed("options"):
		pressed_action = "options"
	elif event.is_action_pressed("mute"):
		opts.mute = not opts.mute
		_apply_volume()
		_save()
	elif event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
	elif OS.is_debug_build() and event.is_action_pressed("debug_autoplay"):
		autoplay = not autoplay
	elif OS.is_debug_build() and event.is_action_pressed("debug_invincible"):
		invincible = not invincible
	elif OS.is_debug_build() and event.is_action_pressed("debug_unlock"):
		unlock_all_debug = not unlock_all_debug
	if pressed_action != "":
		_start_audio()
		_on_action(pressed_action, tap_pos)


func _toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _menu_step(d: int) -> void:
	_set_level(posmod(level_idx + d, LEVELS.size()))
	menu_rot_target += d * LANE
	_sfx(sfx_tick)


## Screen-space layout of the clickable things (shared by _draw and touch handling).
func _ui_scale() -> float:
	var vs := get_viewport_rect().size
	return minf(vs.x / 1280.0, vs.y / 720.0)


func _options_button() -> Rect2:
	var vs := get_viewport_rect().size
	return Rect2(vs.x - 250, 0, 250, 64)


func _menu_button() -> Rect2:
	return Rect2(0, get_viewport_rect().size.y - 70, 230, 70)


func _option_row(i: int) -> Rect2:
	var vs := get_viewport_rect().size
	var h := 47.0
	var top := vs.y * 0.5 - OPTION_ITEMS.size() * h * 0.5 + 44
	return Rect2(vs.x * 0.5 - 380, top + i * h, 760, h - 6)


func _on_action(a: String, p: Vector2) -> void:
	var vs := get_viewport_rect().size
	match state:
		State.MENU:
			if a == "tap":
				if _options_button().has_point(p):
					a = "options"
				elif p.x < vs.x * 0.28:
					a = "left"
				elif p.x > vs.x * 0.72:
					a = "right"
				else:
					a = "confirm"
			if a == "confirm":
				if is_unlocked(level_idx):
					start_game(level_idx)
				else:
					shake = 1.0
					_sfx(sfx_buzz)
			elif a == "left" or a == "right":
				_menu_step(-1 if a == "left" else 1)
			elif a == "options" or a == "down" or a == "up":
				state = State.OPTIONS
				opt_idx = 0
				reset_armed = false
				_sfx(sfx_tick)
		State.OPTIONS:
			if a == "tap":
				var hit := -1
				for i in OPTION_ITEMS.size():
					if _option_row(i).has_point(p):
						hit = i
				if hit == -1:
					return
				opt_idx = hit
				a = "left" if p.x < vs.x * 0.5 and hit < N_STEPPABLE else "confirm"
				if hit < N_VOLUMES and p.x >= vs.x * 0.5:
					a = "right"
			match a:
				"up":
					opt_idx = posmod(opt_idx - 1, OPTION_ITEMS.size())
					reset_armed = false
					_sfx(sfx_tick)
				"down":
					opt_idx = posmod(opt_idx + 1, OPTION_ITEMS.size())
					reset_armed = false
					_sfx(sfx_tick)
				"left", "right":
					_change_option(-1 if a == "left" else 1)
				"confirm":
					_change_option(0)
				"back", "options":
					_leave_options()
		State.PLAY:
			if a == "back":
				go_menu()
		State.DEAD:
			if a == "tap" and _menu_button().has_point(p):
				a = "back"
			if a == "back":
				go_menu()
			elif (a == "confirm" or a == "tap") and dead_t >= RESTART_LOCK:
				start_game(play_idx)


func _leave_options() -> void:
	state = State.MENU
	reset_armed = false
	_save()
	_sfx(sfx_tick)


## d = -1/+1 for left/right, 0 for confirm.
func _change_option(d: int) -> void:
	var item: String = OPTION_ITEMS[opt_idx]
	match item:
		"MASTER VOLUME", "MUSIC VOLUME", "SFX VOLUME", "VOICE VOLUME":
			var key: String = VOLUME_KEYS[item]
			var step := d if d != 0 else 1
			var v: int = int(opts[key]) + step
			if d == 0 and v > 10:
				v = 0
			opts[key] = clampi(v, 0, 10)
			if key == "master" and opts.mute and opts.master > 0:
				opts.mute = false
		"MUTE":
			opts.mute = not opts.mute
		"FLAMING":
			opts.flaming = not opts.flaming
		"SCREEN PULSE":
			opts.pulse = posmod(int(opts.pulse) + (d if d != 0 else 1), PULSE_NAMES.size())
		"FLASHES":
			opts.flashes = not opts.flashes
		"RESET RECORDS":
			if d != 0:
				return
			if reset_armed:
				bests.fill(0.0)
				reset_armed = false
				if not is_unlocked(level_idx):
					_set_level(0)
				_sfx(sfx_buzz)
				_save()
				return
			reset_armed = true
		"BACK":
			if d == 0:
				_leave_options()
			return
	_apply_volume()
	_save()
	_sfx(sfx_tick)


func _input_dir() -> int:
	var l := held_left
	var r := held_right
	var half := get_viewport_rect().size.x * 0.5
	for x in touches.values():
		if x < half:
			l = true
		else:
			r = true
	if l and r:
		return last_dir
	return -1 if l else (1 if r else 0)


# ---------------------------------------------------------------- game flow

func start_game(idx := -1) -> void:
	if state == State.DEAD:
		flamer.cut()
	if idx >= 0:
		play_idx = idx
		_set_level(idx)
	walls.clear()
	pattern_log.clear()
	last_end = 0.0
	time = 0.0
	speed_mult = 1.0
	player_speed = lv.player
	theta = fposmod(-PI / 2.0 - rot, TAU)  # player starts at the top of the screen
	last_pattern = -1
	milestone_idx = 0
	milestone_flash = 0.0
	new_record = false
	unlocked_msg = ""
	unlocked_t = 0.0
	intro = 1.0
	hue = lv.hue
	rot_dir = 1.0 if randf() < 0.5 else -1.0
	rot_speed = lv.rot0
	next_reverse = 3.0 + randf() * 3.0
	spin_burst = 0.0
	state = State.PLAY
	music.volume_db = -4.0
	_sfx(sfx_start)


func go_menu() -> void:
	state = State.MENU
	flamer.on_menu()
	walls.clear()
	music.volume_db = -4.0
	menu_rot = rot
	menu_rot_target = rot
	_save()


func _die() -> void:
	state = State.DEAD
	dead_t = 0.0
	flash = 1.0
	shake = 1.0
	if time > bests[play_idx] and not autoplay and not invincible:
		bests[play_idx] = time
		new_record = true
	flamer.on_death(_death_context(), opts.flaming)
	flame_t = 0.0
	_save()
	music.volume_db = -14.0
	_sfx(sfx_death)


## What the flamer needs to pick a pool.
func _death_context() -> Dictionary:
	var nxt := INF
	for m in MILESTONES:
		if m[0] > time:
			nxt = minf(nxt, m[0])
	if not unlocks_of(play_idx).is_empty() and bests[play_idx] < UNLOCK_TIME and UNLOCK_TIME > time:
		nxt = minf(nxt, UNLOCK_TIME)
	return {"time": time, "level": play_idx, "record": new_record, "near": time >= 7.0 and nxt - time <= Flamer.NEAR_WINDOW,
		"hyper": play_idx >= 3 and play_idx <= 5, "final": play_idx == 6}


## Levels that become playable once `idx` has been survived for UNLOCK_TIME seconds.
func unlocks_of(idx: int) -> Array:
	var out := []
	for L in LEVELS:
		if L.unlock == idx:
			out.append(L.name)
	return out


# ---------------------------------------------------------------- simulation

func _process(delta: float) -> void:
	_pump_music(delta)
	delta = minf(delta, 1.0 / 20.0)
	var steps := int(ceil(delta / (1.0 / 120.0)))
	for i in steps:
		_sim(delta / steps)
	_update_fx(delta)
	queue_redraw()


func _sim(dt: float) -> void:
	clock += dt
	match state:
		State.PLAY:
			var prev_t := time
			time += dt
			speed_mult = 1.0 + minf(time, 90.0) * 0.0045
			var v := wall_speed()
			for w in walls:
				w.d -= v * dt
			last_end -= v * dt
			if not walls.is_empty() and walls[0].d + walls[0].t < 0.0:
				walls = walls.filter(func(w): return w.d + w.t > 0.0)
			while last_end < SPAWN_D:
				_spawn_pattern()
			var dir := _bot_dir() if autoplay else _input_dir()
			if dir != 0:
				_move_player(dir * player_speed * dt)
			if not invincible and _player_hit():
				_die()
				return
			if milestone_idx + 1 < MILESTONES.size() and time >= MILESTONES[milestone_idx + 1][0]:
				milestone_idx += 1
				milestone_flash = 1.0
				if lv.sat > 0.0:
					hue = fposmod(hue + 0.17, 1.0)
				_sfx(sfx_chime)
			if prev_t < UNLOCK_TIME and time >= UNLOCK_TIME and not autoplay and not invincible:
				var newly := []
				for n in unlocks_of(play_idx):
					if bests[play_idx] < UNLOCK_TIME:
						newly.append(n)
				if not newly.is_empty():
					bests[play_idx] = maxf(bests[play_idx], time)
					_save()
					unlocked_msg = "%s UNLOCKED" % ", ".join(newly)
					unlocked_t = 3.5
					_sfx(sfx_unlock)
			unlocked_t = maxf(0.0, unlocked_t - dt)
			_world_rotation(dt)
		State.DEAD:
			dead_t += dt
			rot_speed = lerpf(rot_speed, 0.15, 1.0 - exp(-dt * 4.0))
			rot += rot_speed * rot_dir * dt
		State.MENU, State.OPTIONS:
			menu_rot = lerpf(menu_rot, menu_rot_target, 1.0 - exp(-dt * 14.0))
			menu_rot_target += 0.35 * dt
			menu_rot += 0.35 * dt
			rot = menu_rot


func wall_speed() -> float:
	return float(lv.wall) * speed_mult


func _world_rotation(dt: float) -> void:
	next_reverse -= dt
	if next_reverse <= 0.0:
		if randf() < lv.spin:
			spin_burst = 0.45            # quick spin in the current direction
		else:
			rot_dir = -rot_dir
		next_reverse = beat_len * (lv.rev[0] + randi() % (lv.rev[1] - lv.rev[0] + 1))
	var target: float = (lv.rot0 + minf(time, 80.0) * lv.rot_gain) * (2.6 if spin_burst > 0.0 else 1.0)
	spin_burst -= dt
	rot_speed = lerpf(rot_speed, target, 1.0 - exp(-dt * 6.0))
	rot += rot_speed * rot_dir * dt


func lane_of(a: float) -> int:
	return int(floor(fposmod(a, TAU) / LANE)) % SIDES


## Player position expressed as hexagon "vertex radius" at angle a, so it can be compared with walls.
func hex_r_at(a: float) -> float:
	var c := (lane_of(a) + 0.5) * LANE
	return PLAYER_R * cos(angle_difference(c, fposmod(a, TAU))) / cos(LANE * 0.5)


func lane_blocked(lane: int, h: float) -> bool:
	for w in walls:
		if w.lane == lane and w.d <= h and h <= w.d + w.t:
			return true
	return false


func _player_hit() -> bool:
	return lane_blocked(lane_of(theta), hex_r_at(theta))


func _move_player(da: float) -> void:
	var cur := lane_of(theta)
	var nt := theta + da
	var nl := lane_of(nt)
	if nl != cur and lane_blocked(nl, hex_r_at(nt)):
		# slide against the wall side: clamp to the lane boundary
		var lo := cur * LANE
		theta = lo + 0.0005 if da < 0.0 else lo + LANE - 0.0005
	else:
		theta = fposmod(nt, TAU)


# ---------------------------------------------------------------- patterns
# A row is [mask, offset_s, thickness_s]; bit i of mask blocks lane i.
# Times are scaled by the level's tsc and converted to distance with the current wall speed,
# so every gap stays passable at the level's player rotation speed.

const PATTERN_NAMES := ["single", "whirlpool", "alternating", "spiral", "zigzag", "bars", "two-gaps", "ladder", "double-whirl", "pinwheel", "double-zig"]

func _pattern_rows(id: int) -> Array:
	var rows := []
	match id:
		0:
			rows.append([0b111110, 0.0, 0.11])
		1:
			for i in 3:
				rows.append([0b111110 if i % 2 == 0 else 0b110111, i * 0.60, 0.11])
		2:
			for i in 4:
				rows.append([0b010101 if i % 2 == 0 else 0b101010, i * 0.34, 0.10])
		3:
			for i in 9:
				var open := (1 << (i % 6)) | (1 << ((i + 1) % 6))
				rows.append([0b111111 & ~open, i * 0.19, 0.19])
		4:
			for i in 6:
				rows.append([0b111111 & ~(1 << (i % 2)), i * 0.30, 0.09])
		5:
			for i in 4:
				rows.append([0b000111 if i % 2 == 0 else 0b111000, i * 0.40, 0.10])
		6:
			rows.append([0b110110, 0.0, 0.11])
			rows.append([0b011011, 0.44, 0.11])
		7:
			# one solid lane-wide spine with alternating side gates
			for i in 5:
				rows.append([0b000001 | (0b001000 if i % 2 == 0 else 0b100000), i * 0.3, 0.12])
		8:
			# two gaps that step one lane per row
			for i in 6:
				var m := 0b110110
				var s := i % 3
				rows.append([((m << s) | (m >> (6 - s))) & 0b111111, i * 0.26, 0.10])
		9:
			# rotating half: a 3-lane wall that turns one lane per row (contiguous)
			for i in 10:
				var m := 0b000111
				var s := i % 6
				rows.append([((m << s) | (m >> (6 - s))) & 0b111111, i * 0.17, 0.17])
		10:
			for i in 5:
				rows.append([0b110110 if i % 2 == 0 else 0b011011, i * 0.32, 0.09])
	return rows


func _spawn_pattern() -> void:
	var pool: Array = lv.pool
	if time < lv.early_t and not lv.early.is_empty():
		pool = lv.early
	var id: int = pool[randi() % pool.size()]
	if id == last_pattern:
		id = pool[randi() % pool.size()]
	last_pattern = id
	pattern_log.append(PATTERN_NAMES[id])
	var v := wall_speed()
	var sc: float = lv.tsc / sqrt(speed_mult)
	var start: float = SPAWN_D if walls.is_empty() else last_end + lv.gap / sqrt(speed_mult) * v
	start = maxf(start, SPAWN_D)
	var k := randi() % SIDES
	var mirror := randf() < 0.5
	for row in _pattern_rows(id):
		var mask: int = row[0]
		var d: float = start + row[1] * v * sc
		var t: float = row[2] * v * sc
		for l in SIDES:
			if mask & (1 << l):
				var lm := SIDES - 1 - l if mirror else l
				var lane := (lm + k) % SIDES
				walls.append({"lane": lane, "d": d, "t": t})
		last_end = maxf(last_end, d + t)
	walls.sort_custom(func(a, b): return a.d + a.t < b.d + b.t)


# ---------------------------------------------------------------- debug bot
# Planner: dynamic programming over (time step, angle bin). It is conservative
# (assumes a slightly slower player and treats a lane as blocked over the whole orbit band),
# so if it survives, the patterns are passable at the real rotation speed.
const BOT_DT := 1.0 / 60.0
var BOT_BINS_PER_LANE := 7        # set per level so one bin per step is just below the real turn speed
const BOT_STEPS := 96             # 1.6 s horizon
var bot_timer := 0.0
var bot_choice := 0
var bot_stuck := 0

func _bot_dir() -> int:
	bot_timer -= 1.0 / 120.0
	if bot_timer > 0.0:
		return bot_choice
	bot_timer = BOT_DT
	BOT_BINS_PER_LANE = int(ceil(LANE / (player_speed * BOT_DT) + 0.001))
	var nb := SIDES * BOT_BINS_PER_LANE
	var v := wall_speed()
	var h0 := PLAYER_R - 2.0
	var h1 := PLAYER_R / cos(LANE * 0.5) + 2.0
	var blocked := PackedByteArray()
	blocked.resize((BOT_STEPS + 1) * SIDES)
	for w in walls:
		if w.d - h1 > v * BOT_DT * BOT_STEPS:
			continue
		var s0 := maxi(0, int(floor((w.d - h1) / (v * BOT_DT))))
		var s1 := mini(BOT_STEPS, int(ceil((w.d + w.t - h0) / (v * BOT_DT))))
		for st in range(s0, s1 + 1):
			blocked[st * SIDES + w.lane] = 1
	var alive := PackedByteArray()
	alive.resize((BOT_STEPS + 1) * nb)
	for b in nb:
		alive[BOT_STEPS * nb + b] = 1 - blocked[BOT_STEPS * SIDES + int(b / float(BOT_BINS_PER_LANE))]
	for st in range(BOT_STEPS - 1, -1, -1):
		var nx := (st + 1) * nb
		for b in nb:
			if blocked[st * SIDES + int(b / float(BOT_BINS_PER_LANE))]:
				continue
			if alive[nx + b] or alive[nx + posmod(b - 1, nb)] or alive[nx + posmod(b + 1, nb)]:
				alive[st * nb + b] = 1
	var cb := int(fposmod(theta, TAU) / (LANE / BOT_BINS_PER_LANE)) % nb
	var best_score := -1.0
	var pick := 0
	for d in [0, -1, 1]:
		var b2 := posmod(cb + d, nb)
		if not alive[nb + b2]:
			continue
		var score := 1.0 + (0.3 if d == bot_choice else 0.0) + (0.2 if d == 0 else 0.0)
		var inlane := b2 % BOT_BINS_PER_LANE
		score -= 0.06 * absf(inlane - (BOT_BINS_PER_LANE - 1) * 0.5)
		if score > best_score:
			best_score = score
			pick = d
	if best_score < 0.0:
		bot_stuck += 1
	bot_choice = pick
	return pick


# ---------------------------------------------------------------- visuals

func _pulse_amt() -> float:
	return [1.0, 0.4, 0.0][int(opts.pulse)] * float(lv.pulse)


func _update_fx(delta: float) -> void:
	# beat clock: prefer the real playback position, fall back to our own clock
	if audio_started and music.playing:
		music_clock += delta
		var pos := music.get_playback_position()
		if pos > 0.0:
			pos += AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			music_clock = pos
	else:
		music_clock += delta
	var beat := int(floor(music_clock / beat_len))
	if beat != last_beat:
		last_beat = beat
		pulse = 1.0
		if beat % int(lv.swap) == 0 and opts.pulse < 2:
			shade_swap = not shade_swap
		if lv.sat == 0.0 and beat % 8 == 0 and state == State.PLAY:
			invert = not invert and opts.flashes
	pulse = maxf(0.0, pulse - delta * 5.0)
	flash = maxf(0.0, flash - delta * 6.0)
	shake = maxf(0.0, shake - delta * 4.0)
	milestone_flash = maxf(0.0, milestone_flash - delta * 1.2)
	intro = maxf(0.0, intro - delta * 3.5)
	tilt_phase += delta * (0.6 if state == State.PLAY else 0.25)
	tilt = 0.80 + 0.07 * sin(tilt_phase) * (1.0 if opts.pulse < 2 else 0.3)
	var target_zoom: float = lv.zoom
	if state == State.DEAD:
		target_zoom = lv.zoom * 1.3
	elif state == State.MENU or state == State.OPTIONS:
		target_zoom = 1.25
	zoom = lerpf(zoom, target_zoom, 1.0 - exp(-delta * (5.0 if state == State.DEAD else 8.0)))
	if state != State.PLAY:
		invert = false
	var drift: float = 0.01 if state != State.PLAY else float(lv.drift)
	hue = fposmod(hue + delta * drift, 1.0)


func _colors() -> Dictionary:
	var p := _pulse_amt()
	var s: float = lv.sat
	var main := Color.from_hsv(hue, s, 1.0)
	var a := Color.from_hsv(hue, s * 0.82, 0.34 + 0.08 * pulse * p)
	var b := Color.from_hsv(hue, s, 0.20 + 0.05 * pulse * p)
	var dark := Color.from_hsv(hue, s * 0.94, 0.10)
	if s == 0.0:
		main = Color(0.95, 0.95, 0.95)
		a = Color(0.30, 0.30, 0.30) + Color(0.06, 0.06, 0.06, 0) * pulse * p
		b = Color(0.16, 0.16, 0.16)
		dark = Color(0.06, 0.06, 0.06)
		if invert:
			main = Color(0.05, 0.05, 0.05)
			a = Color(0.80, 0.80, 0.80)
			b = Color(0.62, 0.62, 0.62)
			dark = Color(0.92, 0.92, 0.92)
	if shade_swap:
		var t := a
		a = b
		b = t
	return {"main": main, "a": a, "b": b, "dark": dark, "ui": Color.from_hsv(hue, s * 0.75, 1.0)}


func _dirv(i: float) -> Vector2:
	return Vector2.from_angle(i * LANE)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var base := minf(vs.x / 1280.0, vs.y / 720.0)
	var p := _pulse_amt()
	var c := vs * 0.5
	if shake > 0.0 and opts.pulse < 2:
		c += Vector2(randf() - 0.5, randf() - 0.5) * 14.0 * shake * base
	var z := base * zoom * (1.0 + 0.045 * pulse * p) * (1.0 + 1.8 * intro * intro)
	var col := _colors()
	var xf := Transform2D(Vector2(z, 0.0), Vector2(0.0, z * tilt), c) * Transform2D(rot, Vector2.ZERO)
	draw_set_transform_matrix(xf)
	var far := vs.length() / (z * 0.6) + 200.0
	# background segments
	for i in SIDES:
		var cc: Color = col.a if i % 2 == 0 else col.b
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, _dirv(i) * far, _dirv(i + 1) * far]), cc)
	# walls
	var mc: Color = col.main
	for w in walls:
		var r0 := maxf(w.d, HEX_R)
		var r1: float = minf(w.d + w.t, far)
		if r1 <= r0:
			continue
		var l: int = w.lane
		draw_colored_polygon(PackedVector2Array([_dirv(l) * r0, _dirv(l + 1) * r0, _dirv(l + 1) * r1, _dirv(l) * r1]), mc)
	# centre hexagon
	var hr := HEX_R * (1.0 + 0.12 * pulse * p)
	var pts := PackedVector2Array()
	for i in SIDES:
		pts.append(_dirv(i) * hr)
	draw_colored_polygon(pts, col.dark)
	pts.append(pts[0])
	draw_polyline(pts, mc, 5.0 / z * base * 1.4, true)
	# player
	if state == State.PLAY or state == State.DEAD:
		var u := Vector2.from_angle(theta)
		var pp := u * PLAYER_R
		var n := u.orthogonal()
		var tri := PackedVector2Array([pp + u * 10.0, pp - u * 4.0 + n * 7.5, pp - u * 4.0 - n * 7.5])
		var pc: Color = mc if state == State.PLAY else (Color.WHITE if int(dead_t * 10.0) % 2 == 0 else mc)
		draw_colored_polygon(tri, pc)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# flashes
	if opts.flashes:
		if flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, flash * 0.6))
		if milestone_flash > 0.6:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, (milestone_flash - 0.6) * 0.8))
	match state:
		State.MENU:
			_draw_menu(vs, col)
		State.OPTIONS:
			_draw_options(vs, col)
		State.PLAY:
			_draw_hud(vs, col)
		State.DEAD:
			_draw_hud(vs, col)
			_draw_game_over(vs, col)


func _panel(x0: float, y0: float, x1: float, y1: float, slant: float, color := Color(0, 0, 0, 0.85)) -> void:
	draw_colored_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1 - slant, y1), Vector2(x0 + slant, y1)]), color)


func _text(pos: Vector2, s: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, f: Font = null) -> void:
	draw_string(f if f else font, pos, s, align, width, size, color)


func fmt_time(t: float) -> String:
	return "%d.%02d" % [int(t), int(fposmod(t, 1.0) * 100.0)]


func _draw_hud(vs: Vector2, col: Dictionary) -> void:
	var w := vs.x
	var best: float = bests[play_idx]
	# time, top right
	_panel(w - 330, 0, w, 74, -30)
	_text(Vector2(w - 300, 26), "TIME", 18, Color(1, 1, 1, 0.7))
	_text(Vector2(w - 330, 64), fmt_time(time), 46, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 310)
	_text(Vector2(w - 300, 96), "BEST " + fmt_time(maxf(best, time if state == State.PLAY else best)), 18, Color(1, 1, 1, 0.75))
	# milestone, top left
	var m: String = MILESTONES[milestone_idx][1]
	var size := 30 + int(18.0 * milestone_flash)
	_panel(0, 0, 300, 54, -26)
	_text(Vector2(18, 40), m, size, col.ui.lerp(Color.WHITE, milestone_flash))
	if milestone_idx + 1 < MILESTONES.size():
		var a: float = MILESTONES[milestone_idx][0]
		var b: float = MILESTONES[milestone_idx + 1][0]
		var f := clampf((time - a) / (b - a), 0.0, 1.0)
		draw_rect(Rect2(18, 46, 230 * f, 4), col.ui)
	_text(Vector2(18, 78), lv.name, 15, Color(1, 1, 1, 0.55))
	if unlocked_t > 0.0 and state == State.PLAY:
		var al := clampf(unlocked_t, 0.0, 1.0)
		_panel(w * 0.5 - 340, 96, w * 0.5 + 340, 150, -26, Color(0, 0, 0, 0.8 * al))
		_text(Vector2(0, 134), unlocked_msg, 30, Color(1, 1, 1, al), HORIZONTAL_ALIGNMENT_CENTER, w)
	if autoplay or invincible:
		_text(Vector2(18, vs.y - 18), "DEBUG %s%s" % ["AUTO " if autoplay else "", "INVINCIBLE" if invincible else ""], 16, Color(1, 1, 0.4))


func _draw_game_over(vs: Vector2, col: Dictionary) -> void:
	var a := clampf(dead_t * 8.0, 0.0, 1.0)
	var y := vs.y * 0.60
	_panel(vs.x * 0.5 - 380, y, vs.x * 0.5 + 380, y + 190, -40, Color(0, 0, 0, 0.85 * a))
	_text(Vector2(0, y + 30), "%s  -  %s" % [lv.name, lv.diff], 17, Color(1, 1, 1, 0.6 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 80), "GAME OVER", 54, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 122), "TIME %s     BEST %s" % [fmt_time(time), fmt_time(bests[play_idx])], 26, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if new_record and int(clock * 4.0) % 2 == 0:
		_text(Vector2(0, y - 16), "NEW RECORD", 32, col.ui.lerp(Color.WHITE, 0.3), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if unlocked_msg != "":
		_text(Vector2(0, y - 54), unlocked_msg, 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 166), "SPACE / TAP TO RETRY     ESC: MENU", 20, Color(1, 1, 1, 0.75 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if flamer.line_text != "":
		var fa := clampf((dead_t - 0.15) * 5.0, 0.0, 1.0)
		var fy := vs.y * 0.17
		_panel(vs.x * 0.5 - 470, fy, vs.x * 0.5 + 470, fy + 96, -24, Color(0, 0, 0, 0.72 * fa))
		draw_multiline_string(font, Vector2(vs.x * 0.5 - 440, fy + 38), "\u201C%s\u201D" % flamer.line_text,
			HORIZONTAL_ALIGNMENT_CENTER, 880, 25, 2, Color(1, 1, 1, fa))
	var mb := _menu_button()
	_panel(mb.position.x, mb.position.y + 10, mb.end.x, mb.end.y, 0, Color(0, 0, 0, 0.75 * a))
	_text(Vector2(mb.position.x + 24, mb.end.y - 20), "<  MENU", 24, Color(1, 1, 1, a))


func _small_hex(center: Vector2, r: float, color: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in SIDES + 1:
		pts.append(center + Vector2.from_angle(i * LANE + PI / 6.0) * r)
	if filled:
		draw_colored_polygon(pts.slice(0, SIDES), color)
	else:
		draw_polyline(pts, color, 2.0, true)


func _draw_menu(vs: Vector2, col: Dictionary) -> void:
	_panel(vs.x * 0.5 - 420, 30, vs.x * 0.5 + 420, 150, -50)
	_text(Vector2(0, 118), "HEXAPULSE", 84, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	# options button (top right)
	var ob := _options_button()
	_panel(ob.position.x, 0, ob.end.x, ob.end.y, -24)
	_text(Vector2(ob.position.x + 40, 42), "OPTIONS (O)", 20, Color(1, 1, 1, 0.85))
	var unlocked := is_unlocked(level_idx)
	var y := vs.y - 230
	var sx := (randf() - 0.5) * 16.0 * shake
	_panel(vs.x * 0.5 - 360 + sx, y, vs.x * 0.5 + 360 + sx, y + 140, -36)
	_text(Vector2(sx, y + 26), "LEVEL %d / %d" % [level_idx + 1, LEVELS.size()], 16, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var name_col: Color = col.ui.lerp(Color.WHITE, 0.25) if unlocked else Color(1, 1, 1, 0.35)
	_text(Vector2(sx, y + 72), lv.name if unlocked else "LOCKED", 44, name_col, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if unlocked:
		_text(Vector2(sx, y + 106), "DIFFICULTY: %s     BEST: %s" % [lv.diff, fmt_time(bests[level_idx])], 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	else:
		var req: String = LEVELS[lv.unlock].name
		_text(Vector2(sx, y + 106), "SURVIVE %d SECONDS ON %s TO UNLOCK" % [int(UNLOCK_TIME), req], 19, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
		_text(Vector2(sx, y + 128), "(BEST THERE: %s)" % fmt_time(bests[lv.unlock]), 15, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(vs.x * 0.5 - 330 + sx, y + 80), "<", 40, Color(1, 1, 1, 0.8))
	_text(Vector2(vs.x * 0.5 + 306 + sx, y + 80), ">", 40, Color(1, 1, 1, 0.8))
	# level dots
	for i in LEVELS.size():
		var cpos := Vector2(vs.x * 0.5 + (i - (LEVELS.size() - 1) * 0.5) * 34.0, y - 26)
		var on := i == level_idx
		var dc := Color.WHITE if is_unlocked(i) else Color(1, 1, 1, 0.3)
		if bests[i] >= UNLOCK_TIME:
			dc = col.ui.lerp(Color.WHITE, 0.4)
		_small_hex(cpos, 11.0 if on else 8.0, dc, on or bests[i] >= UNLOCK_TIME)
	if int(clock * 2.0) % 2 == 0:
		_text(Vector2(0, vs.y - 48), "PRESS SPACE / TAP TO START" if unlocked else "LOCKED", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, vs.y - 16), "A/D or ARROWS: rotate / pick level  -  touch: hold left/right half  -  M: mute  -  F: fullscreen", 14, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, vs.x, font_thin)


func _option_value(i: int) -> String:
	match OPTION_ITEMS[i]:
		"MASTER VOLUME":
			return "%d%%" % (int(opts.master) * 10)
		"MUSIC VOLUME":
			return "%d%%" % (int(opts.music) * 10)
		"SFX VOLUME":
			return "%d%%" % (int(opts.sfx) * 10)
		"VOICE VOLUME":
			return "%d%%" % (int(opts.voice) * 10)
		"FLAMING":
			return "ON" if opts.flaming else "OFF"
		"MUTE":
			return "ON" if opts.mute else "OFF"
		"SCREEN PULSE":
			return PULSE_NAMES[int(opts.pulse)]
		"FLASHES":
			return "ON" if opts.flashes else "OFF"
		"RESET RECORDS":
			return "PRESS AGAIN TO CONFIRM" if reset_armed else ""
	return ""


func _draw_options(vs: Vector2, col: Dictionary) -> void:
	_panel(vs.x * 0.5 - 300, 24, vs.x * 0.5 + 300, 112, -40)
	_text(Vector2(0, 90), "OPTIONS", 60, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	for i in OPTION_ITEMS.size():
		var r := _option_row(i)
		var sel := i == opt_idx
		_panel(r.position.x, r.position.y, r.end.x, r.end.y, -18, Color(0, 0, 0, 0.88 if sel else 0.6))
		var tc: Color = col.ui.lerp(Color.WHITE, 0.35) if sel else Color(1, 1, 1, 0.8)
		_text(Vector2(r.position.x + 36, r.end.y - 14), OPTION_ITEMS[i], 24, tc)
		var v := _option_value(i)
		if i < N_VOLUMES:
			var key: String = VOLUME_KEYS[OPTION_ITEMS[i]]
			var bx := r.position.x + 400
			for s in 10:
				var on: bool = s < int(opts[key])
				draw_rect(Rect2(bx + s * 24, r.position.y + 14, 18, r.size.y - 28), (col.ui if on else Color(1, 1, 1, 0.18)))
			_text(Vector2(r.end.x - 110, r.end.y - 14), v, 22, tc, HORIZONTAL_ALIGNMENT_RIGHT, 70)
		else:
			_text(Vector2(r.end.x - 420, r.end.y - 14), v, 22, tc, HORIZONTAL_ALIGNMENT_RIGHT, 380)
		if sel and i < N_STEPPABLE:
			_text(Vector2(r.position.x + 8, r.end.y - 14), "<", 24, tc)
			_text(Vector2(r.end.x - 26, r.end.y - 14), ">", 24, tc)
	_text(Vector2(0, vs.y - 16), "UP/DOWN: select   LEFT/RIGHT: change   SPACE: toggle   ESC: back   -   touch: tap left/right half of a row", 14, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, vs.x, font_thin)
