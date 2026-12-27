extends SceneTree

const Geo = preload("res://places/geo.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	Geo.save({"options":{"engine":150,"road":-22,"ambient":"invalid"}})
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var signatures := {}
	for i in 3:
		var menu = game.menu
		menu.garage_button.pressed.emit()
		var panel = menu.planner
		var levels = [panel.get_node("engine"),panel.get_node("road"),panel.get_node("ambient")]
		if i==0:
			verify(levels[0].value==100 and levels[1].value==0 and levels[2].value==70,"corrupt levels")
		for j in 3:
			levels[j].value = 100 if i==j else 0
		panel.find_child("Select"+str(i),true,false).pressed.emit()
		menu.launch(-1)
		for tick in 4: await physics_frame
		var mixer = game.motor_audio
		var voices = mixer.voices
		for voice in voices.values():
			if not voice.playing: voice.play()
		signatures[hash(voices.motor.stream.data)] = true
		for tick in 3:
			paused = true
			await process_frame
			for voice in voices.values(): verify(voice.stream_paused,"pause")
			paused = false
			await process_frame
			for voice in voices.values(): verify(not voice.stream_paused,"resume")
		mixer.traffic = {"cars":[{"at":game.car.map_position+Vector3.RIGHT*130.,"speed":10.},{"at":game.car.map_position+Vector3.RIGHT*5.,"speed":18.}]}
		game.car.surface = "dirt"
		game.car.speed_mps = -30.
		game.car.throttle = 1.
		game.car.wheel_data = [{"slip":-.4}]
		game.car.linear_velocity = Vector3.BACK*30.
		mixer._physics_process(.016)
		for group in 3:
			for channel in [["motor","intake"],["gravel","skid","bump"],["wind","traffic"]][group]:
				verify((voices[channel].volume_db>-65)==(group==i),"isolation "+channel)
		verify(voices.asphalt.volume_db< -65,"gravel bleed")
		if i==0:
			var before = voices.motor.pitch_scale
			var intake = voices.intake.volume_db
			game.car.gear = 2
			game.car.rpm = 4900.
			mixer._physics_process(.016)
			verify(voices.intake.volume_db<intake and voices.motor.pitch_scale>before,"gear/load modulation")
			for frame in 20: mixer._physics_process(.016)
			verify(absf(voices.intake.volume_db-intake)<.01,"shift cut release")
		mixer.traffic.cars.clear()
		game.car.speed_mps = 0.
		game.car.linear_velocity = Vector3.ZERO
		mixer.impact = 0.
		mixer._physics_process(.016)
		verify(voices.traffic.volume_db< -65,"traffic off")
		if i==1: verify(voices.bump.volume_db>-65,"abrupt stop impact")
		if i==1:
			mixer.impact = 0.
			game.car.linear_velocity = Vector3.BACK*30.
			game.car.recover()
			mixer._physics_process(.016)
			game.car.linear_velocity = Vector3.ZERO
			game.car.reset_pending = false
			mixer._physics_process(.016)
			verify(voices.bump.volume_db< -65,"recovery impact")
		game.show_menu()
		await process_frame
		await process_frame
		verify(not is_instance_valid(mixer),"teardown")
	OS.delay_msec(170)
	for tick in 5: await process_frame
	verify(signatures.size()==3,"three engine signatures")
	print("Audio review failures ",failed)
	quit(int(failed))
