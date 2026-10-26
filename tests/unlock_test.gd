## Headless test: godot --headless --path . -s tests/unlock_test.gd
## Checks the unlock chain, the live 60 s unlock, NEW RECORD and persistence. Backs up/restores the save.
extends SceneTree

func _initialize() -> void:
	var p := ProjectSettings.globalize_path("user://hexapulse.cfg")
	var had := FileAccess.file_exists(p)
	var backup := FileAccess.get_file_as_bytes(p) if had else PackedByteArray()
	DirAccess.remove_absolute(p)
	var main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	var ok := true
	var lock := []
	for i in 7: lock.append(main.is_unlocked(i))
	print("fresh unlocks ", lock); ok = ok and lock == [true, true, true, false, false, false, false]
	# live unlock: play PULSE, keep walls away, cross 60 s
	main.start_game(0)
	main.time = 59.9
	main.walls.clear(); main.last_end = 1e9
	for k in 24: main._sim(1.0 / 120.0)
	print("live msg '%s'  best %.2f  hyper unlocked %s" % [main.unlocked_msg, main.bests[0], main.is_unlocked(3)])
	ok = ok and main.unlocked_msg == "HYPER PULSE UNLOCKED" and main.is_unlocked(3)
	main._die()
	print("record on death ", main.new_record, " best ", snapped(main.bests[0], 0.01))
	ok = ok and main.new_record
	main.start_game(0); main.time = 10.0; main._die()
	print("short run record? ", main.new_record); ok = ok and not main.new_record
	main.start_game(1); main.invincible = true; main.time = 80.0; main._die(); main.invincible = false
	print("invincible saved? ", main.bests[1]); ok = ok and main.bests[1] == 0.0
	# chain: SINGULARITY needs HYPER OVERDRIVE
	main.bests[2] = 61.0; main.bests[5] = 0.0
	print("hyper od ", main.is_unlocked(5), " sing ", main.is_unlocked(6)); ok = ok and main.is_unlocked(5) and not main.is_unlocked(6)
	main.bests[5] = 60.0; ok = ok and main.is_unlocked(6)
	main._save()
	var b0: float = main.bests[0]
	main.queue_free(); await process_frame
	var m2 = load("res://game/main.tscn").instantiate(); root.add_child(m2); await process_frame
	print("reloaded bests ", m2.bests); ok = ok and abs(m2.bests[0] - b0) < 0.01 and m2.is_unlocked(6)
	print("UNLOCK TEST ", "PASS" if ok else "FAIL")
	DirAccess.remove_absolute(p)
	if had:
		var f := FileAccess.open(p, FileAccess.WRITE); f.store_buffer(backup); f.close()
	quit()
