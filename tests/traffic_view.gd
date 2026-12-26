extends SceneTree
# Render from the player camera with and without the AI layer in a frozen
# world. A frustum check alone can count vehicles hidden by buildings.
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func capture():
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run():
	var dir := OS.get_environment("XDG_DATA_HOME")
	if not FileAccess.file_exists(dir+"/traffic-test") or DisplayServer.get_name()=="headless":
		quit(2)
		return
	var failures := 0
	for index in [18,10,0]:
		var game=preload("res://main.tscn").instantiate()
		root.add_child(game)
		game.menu.picker.online.button_pressed = false
		game.menu.options.traffic = 2
		game.menu.start_place(Geo.places()[index])
		for i in 9: await physics_frame
		paused = true
		game.set_physics_process(false)
		game.banner.hide()
		game.traffic_panel.hide()
		game.set_process(false)
		var traffic = game.traffic
		var nearest := INF
		for c in traffic.cars:
			if traffic.on_screen(c.at):
				nearest = minf(nearest,c.at.distance_to(game.car.map_position))
		var frame:Image = await capture()
		frame.save_png(dir+"/view-%d.png"%index)
		traffic.hide()
		var bare:Image = await capture()
		var pixels := 0
		for y in range(frame.get_height()/5,frame.get_height()*4/5):
			for x in frame.get_width():
				var diff := frame.get_pixel(x,y)-bare.get_pixel(x,y)
				if maxf(absf(diff.r),maxf(absf(diff.g),absf(diff.b)))>.12: pixels += 1
		print(index," cars ",traffic.cars.size()," closest in view ",nearest," changed pixels ",pixels)
		if nearest>120. or pixels<20: failures+=1
		game.free()
		paused = false
		await process_frame
	print("Startup visibility failures ",failures)
	quit(int(failures>0))
