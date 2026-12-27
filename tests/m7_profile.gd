extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.traffic = 3
	var storm := "--storm" in OS.get_cmdline_user_args()
	game.menu.options.hour = 0 if storm else 14
	game.menu.options.weather = 2 if storm else 0
	game.menu.start_place(preload("res://places/geo.gd").places()[0])
	var frames := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	var peak := 0
	for i in 310:
		game.pressed = "W" if game.car.speed_mps<7. else ""
		await process_frame
		if paused and not game.blocked_at.is_finite() and not game.tunnel_end:
			paused = false
			game.update_hints()
		if paused or not game.running:
			printerr("Interrupted ",i," ",game.blocked_at," ",game.banner.text)
			quit(1)
			return
		peak = maxi(peak,game.traffic.cars.size())
		var now := Time.get_ticks_usec()
		if i>=70: frames.append((now-last)*.001)
		last = now
	print("Seattle storm ",storm," ",DisplayServer.get_name()," ",root.size," cars ",peak," metres ",game.street_map.trip_metres,
		" video MiB ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576.,
		" frame ms ",preload("res://frame_stats.gd").summary(frames))
	quit(int(peak<10 or game.street_map.trip_metres<1.))
