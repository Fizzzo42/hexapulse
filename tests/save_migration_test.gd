## Headless test: godot --headless --path . -s tests/save_migration_test.gd
## v2.0 saves (no version) get their audio options restored once; bad values are clamped;
## versioned saves keep the player's choices; the bus layout provides Music/SFX at startup.
extends SceneTree

func _load_main():
	var m = load("res://game/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.set_process(false)
	return m

func _initialize() -> void:
	var p := ProjectSettings.globalize_path("user://hexapulse.cfg")
	var had := FileAccess.file_exists(p)
	var backup := FileAccess.get_file_as_bytes(p) if had else PackedByteArray()
	var ok := true
	var buses_at_start := AudioServer.bus_count
	print("buses at startup: ", buses_at_start, " ", [AudioServer.get_bus_name(0), AudioServer.get_bus_name(1) if buses_at_start > 1 else "-", AudioServer.get_bus_name(2) if buses_at_start > 2 else "-"])
	ok = ok and buses_at_start == 3 and AudioServer.get_bus_index("Music") == 1 and AudioServer.get_bus_index("SFX") == 2
	# 1) fresh user
	DirAccess.remove_absolute(p)
	var m = await _load_main()
	print("fresh: ", m.opts, " master dB ", AudioServer.get_bus_volume_db(0), " mute ", AudioServer.is_bus_mute(0))
	ok = ok and m.opts.master == 8 and not m.opts.mute and not AudioServer.is_bus_mute(0) and AudioServer.bus_count == 3
	m.queue_free(); await process_frame
	# 2) v2.0 save: muted, music 0, garbage master, with a record
	var c := ConfigFile.new()
	c.set_value("best", "PULSE", 42.5)
	c.set_value("options", "master", "loud"); c.set_value("options", "music", 0); c.set_value("options", "sfx", 99)
	c.set_value("options", "mute", true); c.set_value("options", "pulse", 7); c.set_value("options", "flashes", false)
	c.set_value("state", "level", 0); c.save(p)
	m = await _load_main()
	print("v2.0 save: ", m.opts, " best ", m.bests[0], " master mute ", AudioServer.is_bus_mute(0), " music mute ", AudioServer.is_bus_mute(1))
	ok = ok and m.opts.master == 8 and m.opts.music == 7 and m.opts.sfx == 8 and not m.opts.mute and m.opts.pulse == 2 and m.opts.flashes == false and m.bests[0] == 42.5
	ok = ok and not AudioServer.is_bus_mute(0) and not AudioServer.is_bus_mute(1)
	# 3) the player now chooses mute + music 3 -> kept after reload (versioned save)
	m.opts.mute = true; m.opts.music = 3; m._save()
	m.queue_free(); await process_frame
	m = await _load_main()
	print("v2.1 save: ", m.opts)
	ok = ok and m.opts.mute and m.opts.music == 3
	# 4) out-of-range numbers are clamped
	c = ConfigFile.new(); c.load(p); c.set_value("options", "master", -4); c.set_value("options", "sfx", 12.0); c.save(p)
	m.queue_free(); await process_frame
	m = await _load_main()
	print("clamped: ", m.opts.master, " ", m.opts.sfx)
	ok = ok and m.opts.master == 0 and m.opts.sfx == 10
	print("SAVE MIGRATION TEST ", "PASS" if ok else "FAIL")
	DirAccess.remove_absolute(p)
	if had:
		var f := FileAccess.open(p, FileAccess.WRITE); f.store_buffer(backup); f.close()
	quit()
