## HEXAPULSE: an original minimalist reflex game. One scene, everything drawn in _draw().
extends Node2D

const SIDES := 6
const LANE := TAU / SIDES
const HEX_R := 58.0           # centre hexagon (vertex radius)
const PLAYER_R := 80.0        # player orbit (circle radius)
const SPAWN_D := 1250.0       # walls spawn this far out (vertex radius)
const ROT_SPEED := 9.6        # player angular speed, rad/s (constant, no acceleration)
const BASE_WALL_SPEED := 600.0
const BEAT := 60.0 / Synth.BPM
const PATTERN_GAP := 0.5      # seconds of free space between patterns
const RESTART_LOCK := 0.12    # seconds after death before a restart key counts
const SAVE_PATH := "user://hexapulse.cfg"
const MILESTONES := [[0.0, "POINT"], [10.0, "LINE"], [20.0, "TRIANGLE"], [30.0, "SQUARE"], [45.0, "PENTAGON"], [60.0, "HEXAGON"]]
const LEVELS := [{"name": "PULSE", "difficulty": "HARD", "hue": 0.55}]

enum State { MENU, PLAY, DEAD }

@export var autoplay := false     # debug bot (F1 in debug builds)
@export var invincible := false   # debug (F2 in debug builds)

var state := State.MENU
var walls: Array = []             # {lane:int, d:float, t:float}
var last_end := 0.0
var theta := -PI / 2.0            # player angle in field space
var time := 0.0
var best := 0.0
var new_record := false
var speed_mult := 1.0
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
var hue := 0.55
var shade_swap := false
var dead_t := 0.0
var milestone_idx := 0
var milestone_flash := 0.0
var clock := 0.0

# menu
var level_idx := 0
var menu_rot := 0.0
var menu_rot_target := 0.0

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
var audio_started := false
var music_clock := 0.0
var last_beat := -1

var font: FontVariation
var font_thin: Font


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	font_thin = ThemeDB.fallback_font
	font = FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 1.0
	font.spacing_glyph = 2
	music = _player(Synth.make_music(), -4.0)
	sfx_start = _player(Synth.make_start(), -6.0)
	sfx_death = _player(Synth.make_death(), -2.0)
	sfx_chime = _player(Synth.make_chime(), -6.0)
	sfx_tick = _player(Synth.make_tick(), -8.0)
	print("HEXAPULSE audio synthesized in %d ms" % (Time.get_ticks_msec() - t0))
	_load_best()
	hue = LEVELS[level_idx].hue
	if OS.get_name() != "Web":
		_start_audio()


func _player(stream: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = db
	add_child(p)
	return p


func _start_audio() -> void:
	if audio_started:
		return
	audio_started = true
	music.play()
	music_clock = 0.0


func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best = float(cfg.get_value("best", LEVELS[0].name, 0.0))


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("best", LEVELS[0].name, best)
	cfg.save(SAVE_PATH)


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	var pressed_action := ""
	if event is InputEventScreenTouch:
		if event.pressed:
			touches[event.index] = event.position.x
			pressed_action = "tap"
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
	elif event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
	elif event is InputEventKey and event.pressed and OS.is_debug_build():
		if event.physical_keycode == KEY_F1:
			autoplay = not autoplay
		elif event.physical_keycode == KEY_F2:
			invincible = not invincible
	if pressed_action != "":
		_start_audio()
		_on_action(pressed_action)


func _toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func _on_action(a: String) -> void:
	match state:
		State.MENU:
			if a == "confirm" or a == "tap":
				start_game()
			elif a == "left" or a == "right":
				var d := -1 if a == "left" else 1
				level_idx = posmod(level_idx + d, LEVELS.size())
				menu_rot_target += d * LANE
				sfx_tick.play()
		State.PLAY:
			if a == "back":
				go_menu()
		State.DEAD:
			if a == "back":
				go_menu()
			elif (a == "confirm" or a == "tap") and dead_t >= RESTART_LOCK:
				start_game()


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

func start_game() -> void:
	walls.clear()
	pattern_log.clear()
	last_end = 0.0
	time = 0.0
	speed_mult = 1.0
	theta = -PI / 2.0 - rot  # player starts at the top of the screen
	theta = fposmod(theta, TAU)
	last_pattern = -1
	milestone_idx = 0
	milestone_flash = 0.0
	new_record = false
	intro = 1.0
	rot_dir = 1.0 if randf() < 0.5 else -1.0
	rot_speed = 1.5
	next_reverse = 3.0 + randf() * 3.0
	state = State.PLAY
	music.volume_db = -4.0
	if audio_started:
		sfx_start.play()


func go_menu() -> void:
	state = State.MENU
	walls.clear()
	music.volume_db = -4.0
	menu_rot = rot
	menu_rot_target = rot


func _die() -> void:
	state = State.DEAD
	dead_t = 0.0
	flash = 1.0
	if time > best and not autoplay and not invincible:
		best = time
		new_record = true
		_save_best()
	music.volume_db = -14.0
	if audio_started:
		sfx_death.play()


# ---------------------------------------------------------------- simulation

func _process(delta: float) -> void:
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
				_move_player(dir * ROT_SPEED * dt)
			if not invincible and _player_hit():
				_die()
				return
			if milestone_idx + 1 < MILESTONES.size() and time >= MILESTONES[milestone_idx + 1][0]:
				milestone_idx += 1
				milestone_flash = 1.0
				hue = fposmod(hue + 0.17, 1.0)
				if audio_started:
					sfx_chime.play()
			_world_rotation(dt)
		State.DEAD:
			dead_t += dt
			rot_speed = lerpf(rot_speed, 0.15, 1.0 - exp(-dt * 4.0))
			rot += rot_speed * rot_dir * dt
		State.MENU:
			menu_rot = lerpf(menu_rot, menu_rot_target, 1.0 - exp(-dt * 14.0))
			menu_rot_target += 0.35 * dt
			menu_rot += 0.35 * dt
			rot = menu_rot


func wall_speed() -> float:
	return BASE_WALL_SPEED * speed_mult


func _world_rotation(dt: float) -> void:
	next_reverse -= dt
	if next_reverse <= 0.0:
		var r := randf()
		if r < 0.25:
			spin_burst = 0.45            # quick spin in the current direction
		else:
			rot_dir = -rot_dir
		next_reverse = BEAT * (4 + randi() % 9)
	var target := (1.5 + minf(time, 80.0) * 0.022) * (2.6 if spin_burst > 0.0 else 1.0)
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
# Times are converted to distance with the current wall speed, so every gap is
# passable at the constant player rotation speed (1 lane takes LANE/ROT_SPEED = 0.11 s).

const PATTERN_NAMES := ["single", "whirlpool", "alternating", "spiral", "zigzag", "bars", "two-gaps", "ladder"]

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
				rows.append([0b000001 | (0b001000 if i % 2 == 0 else 0b100000) , i * 0.3, 0.12])
	return rows


func _spawn_pattern() -> void:
	var pool := [0, 6, 2, 5, 0, 6]
	if time > 6.0:
		pool = [0, 1, 2, 3, 4, 5, 6, 7, 0, 3]
	var id: int = pool[randi() % pool.size()]
	if id == last_pattern:
		id = pool[randi() % pool.size()]
	last_pattern = id
	pattern_log.append(PATTERN_NAMES[id])
	var v := wall_speed()
	var sc := 1.0 / sqrt(speed_mult)
	var start := SPAWN_D if walls.is_empty() else last_end + PATTERN_GAP * v * sc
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
const BOT_BINS_PER_LANE := 7      # 7 bins/lane -> 0.1496 rad per step < real 0.16 rad
const BOT_STEPS := 96             # 1.6 s horizon
var bot_timer := 0.0
var bot_choice := 0
var bot_stuck := 0

func _bot_dir() -> int:
	bot_timer -= 1.0 / 120.0
	if bot_timer > 0.0:
		return bot_choice
	bot_timer = BOT_DT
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
	var beat := int(floor(music_clock / BEAT))
	if beat != last_beat:
		last_beat = beat
		pulse = 1.0
		if beat % 2 == 0:
			shade_swap = not shade_swap
	pulse = maxf(0.0, pulse - delta * 5.0)
	flash = maxf(0.0, flash - delta * 6.0)
	milestone_flash = maxf(0.0, milestone_flash - delta * 1.2)
	intro = maxf(0.0, intro - delta * 3.5)
	tilt_phase += delta * (0.6 if state == State.PLAY else 0.25)
	tilt = 0.80 + 0.07 * sin(tilt_phase)
	var target_zoom := 1.0
	if state == State.DEAD:
		target_zoom = 1.3
	elif state == State.MENU:
		target_zoom = 1.25
	zoom = lerpf(zoom, target_zoom, 1.0 - exp(-delta * (5.0 if state == State.DEAD else 8.0)))
	if state != State.PLAY:
		hue = fposmod(hue + delta * 0.01, 1.0)
	else:
		hue = fposmod(hue + delta * 0.004, 1.0)


func _colors() -> Dictionary:
	var main := Color.from_hsv(hue, 0.85, 1.0)
	var a := Color.from_hsv(hue, 0.70, 0.34 + 0.08 * pulse)
	var b := Color.from_hsv(hue, 0.85, 0.20 + 0.05 * pulse)
	if shade_swap:
		var t := a
		a = b
		b = t
	return {"main": main, "a": a, "b": b, "dark": Color.from_hsv(hue, 0.8, 0.10)}


func _dirv(i: float) -> Vector2:
	return Vector2.from_angle(i * LANE)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var c := vs * 0.5
	var base := minf(vs.x / 1280.0, vs.y / 720.0)
	var z := base * zoom * (1.0 + 0.045 * pulse) * (1.0 + 1.8 * intro * intro)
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
	var hr := HEX_R * (1.0 + 0.12 * pulse)
	var pts := PackedVector2Array()
	for i in SIDES:
		pts.append(_dirv(i) * hr)
	draw_colored_polygon(pts, col.dark)
	pts.append(pts[0])
	draw_polyline(pts, mc, 5.0 / z * base * 1.4, true)
	# player
	if state != State.MENU:
		var u := Vector2.from_angle(theta)
		var p := u * PLAYER_R
		var n := u.orthogonal()
		var tri := PackedVector2Array([p + u * 10.0, p - u * 4.0 + n * 7.5, p - u * 4.0 - n * 7.5])
		var pc: Color = mc if state == State.PLAY else (Color.WHITE if int(dead_t * 10.0) % 2 == 0 else mc)
		draw_colored_polygon(tri, pc)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	# flashes
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, flash * 0.6))
	if milestone_flash > 0.6:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(1, 1, 1, (milestone_flash - 0.6) * 0.8))
	match state:
		State.MENU:
			_draw_menu(vs, col)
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
	# time, top right
	_panel(w - 330, 0, w, 74, -30)
	_text(Vector2(w - 300, 26), "TIME", 18, Color(1, 1, 1, 0.7))
	_text(Vector2(w - 330, 64), fmt_time(time), 46, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 310)
	# milestone, top left
	var m: String = MILESTONES[milestone_idx][1]
	var size := 30 + int(18.0 * milestone_flash)
	_panel(0, 0, 300, 54, -26)
	_text(Vector2(18, 40), m, size, col.main.lerp(Color.WHITE, milestone_flash))
	if milestone_idx + 1 < MILESTONES.size():
		var a: float = MILESTONES[milestone_idx][0]
		var b: float = MILESTONES[milestone_idx + 1][0]
		var f := clampf((time - a) / (b - a), 0.0, 1.0)
		draw_rect(Rect2(18, 46, 230 * f, 4), col.main)
	_text(Vector2(w - 300, 96), "BEST " + fmt_time(maxf(best, time if state == State.PLAY and time > best else best)), 18, Color(1, 1, 1, 0.75))
	if autoplay or invincible:
		_text(Vector2(18, vs.y - 18), "DEBUG %s%s" % ["AUTO " if autoplay else "", "INVINCIBLE" if invincible else ""], 16, Color(1, 1, 0.4))


func _draw_game_over(vs: Vector2, col: Dictionary) -> void:
	var a := clampf(dead_t * 8.0, 0.0, 1.0)
	var y := vs.y * 0.62
	_panel(vs.x * 0.5 - 360, y, vs.x * 0.5 + 360, y + 170, -40, Color(0, 0, 0, 0.85 * a))
	_text(Vector2(0, y + 58), "GAME OVER", 54, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 100), "TIME %s     BEST %s" % [fmt_time(time), fmt_time(best)], 26, Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	if new_record and int(clock * 4.0) % 2 == 0:
		_text(Vector2(0, y - 16), "NEW RECORD", 32, col.main.lerp(Color.WHITE, 0.3), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 145), "SPACE / TAP TO RETRY     ESC: MENU", 20, Color(1, 1, 1, 0.75 * a), HORIZONTAL_ALIGNMENT_CENTER, vs.x)


func _draw_menu(vs: Vector2, col: Dictionary) -> void:
	_panel(vs.x * 0.5 - 420, 30, vs.x * 0.5 + 420, 150, -50)
	_text(Vector2(0, 118), "HEXAPULSE", 84, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	var lv: Dictionary = LEVELS[level_idx]
	var y := vs.y - 210
	_panel(vs.x * 0.5 - 330, y, vs.x * 0.5 + 330, y + 120, -36)
	_text(Vector2(0, y + 26), "LEVEL %d / %d" % [level_idx + 1, LEVELS.size()], 16, Color(1, 1, 1, 0.6), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 70), lv.name, 44, col.main.lerp(Color.WHITE, 0.25), HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, y + 104), "DIFFICULTY: %s     BEST: %s" % [lv.difficulty, fmt_time(best)], 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(vs.x * 0.5 - 300, y + 76), "<", 40, Color(1, 1, 1, 0.8))
	_text(Vector2(vs.x * 0.5 + 276, y + 76), ">", 40, Color(1, 1, 1, 0.8))
	if int(clock * 2.0) % 2 == 0:
		_text(Vector2(0, vs.y - 40), "PRESS SPACE / TAP TO START", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, vs.x)
	_text(Vector2(0, vs.y - 12), "A/D or ARROWS to rotate  -  touch: hold left/right half  -  F: fullscreen", 14, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, vs.x, font_thin)
