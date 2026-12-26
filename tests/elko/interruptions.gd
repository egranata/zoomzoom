extends "../review/controls.gd"

func begin():
	change_scene_to_file("res://main.tscn")
	await wait_ticks(30)
	game = current_scene
	var stream = game.district.stream
	var mode := OS.get_cmdline_user_args()[-1]
	if mode in ["--missing","--truncated","--snapshot"]:
		var start: Vector3 = game.car.position
		check(paused and game.blocked_spawn and stream.stats.failed>0,"Blocked at spawn")
		await tap(KEY_UP)
		check(paused and game.car.position==start,"Failed retry leaves vehicle stationary")
		await tap(KEY_ESCAPE)
		check(not paused and game.menu!=null,"Selector available")
	else:
		check(not paused and game.car.surface=="asphalt","Verified roadway")
		check((stream.stats.write_failures>0)==(mode=="--limited"),"Write failure accounting")
		if mode=="--offline-cache": check(stream.attempts==0,"No network")
	if not failures: print("STATUS OK")
	quit(int(failures>0))
