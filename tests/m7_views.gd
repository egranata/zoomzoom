extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.rate = 0
	if "--rain" in OS.get_cmdline_user_args(): game.menu.options.weather = 2
	var args := OS.get_cmdline_user_args()
	var site := 7 if "--elko" in args else (0 if "--seattle" in args else 18)
	game.menu.start_place(preload("res://places/geo.gd").places()[site])
	for h in [14,18,0]:
		game.conditions.set_hour(h)
		for overhead in [false,true]:
			game.overhead = overhead
			for i in 12:
				if paused and not game.blocked_at.is_finite():
					paused = false
					game.update_hints()
				game.pressed = "X"
				await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := OS.get_environment("M7_VIEWS")
			if not path.is_absolute_path() or image.save_png(path+"/view%d_%d.png"%[h,int(overhead)])!=OK:
				quit(2)
				return
			print(h," overhead ",overhead," ",game.conditions.clock.text)
	quit(int(paused))
