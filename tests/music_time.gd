## godot --headless --path . -s tests/music_time.gd : synth time per level track
extends SceneTree
func _initialize() -> void:
	for k in Synth.STYLES.keys():
		var t0 := Time.get_ticks_msec()
		var j = Synth.MusicJob.new(Synth.STYLES[k])
		while not j.run(100000):
			pass
		var w: AudioStreamWAV = j.wav
		print("%-16s %4d ms  %.2f s loop  peak-check bytes %d" % [k, Time.get_ticks_msec() - t0, w.loop_end / float(Synth.RATE), w.data.size()])
	quit()
