extends SceneTree

const Geo = preload("res://places/geo.gd")

func _initialize(): run.call_deferred()

func run():
	var folder := OS.get_environment("PICTURES")
	if not Geo.offline() or not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	while Time.get_ticks_msec()<5000: await process_frame
	game.menu.start_place(Geo.coordinates("43.615","-116.2023"))
	var district = game.generator()
	var deadline := Time.get_ticks_msec()+30000
	while paused and Time.get_ticks_msec()<deadline: await process_frame
	if paused: quit(1); return
	paused = true
	game.set_process(false)
	game.camera.current = false
	var camera := Camera3D.new()
	camera.environment = game.camera.environment
	camera.far = 2500.
	root.add_child(camera)
	camera.current = true
	for node in game.get_children():
		if node is CanvasLayer: node.hide()
	for shot in [
		["station",414,572,26,12,-23],
		["aisles",1570,690,-65,66,30],
		["river",790,2295,62,58,93],
		["canopy",1568,3052,-5,11,-30],
		["bank",1080,2200,0,30,82],
		["access",598,1806,24,10,20]]:
		var p := Vector2(shot[1],shot[2])
		district.focus(p,true)
		while not district.available(p):
			await process_frame
			if Time.get_ticks_msec()>deadline: quit(1); return
		var target := Vector3(p.x,district.elevation(p.x,p.y)+1.,p.y)
		camera.position = target+Vector3(shot[3],shot[4],shot[5])
		camera.look_at(target)
		for i in 6: await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(folder.path_join(shot[0]+".png"))!=OK:
			quit(1)
			return
		print("Captured ",shot[0])
	quit(int(district.attempts>0))
