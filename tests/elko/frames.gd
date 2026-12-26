extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var start := Time.get_ticks_usec()
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	var car = game.car
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[-1]))
	var path := Curve2D.new()
	for p in source.route: path.add_point(Vector2(p[0],p[1]))
	var initial: Vector3 = car.position
	var frames := []
	await RenderingServer.frame_post_draw
	print("First draw seconds ",(Time.get_ticks_usec()-start)*.000001)
	var previous := Time.get_ticks_usec()
	var dirt := 0
	for i in 1500:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now-previous)/1000.)
		previous=now
		var p := Vector2(car.position.x,car.position.z)
		var target := path.sample_baked(path.get_closest_offset(p)+27.)
		var dir := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var delta := target-p-dir.orthogonal()*1.7
		var steer := -atan(5.32*dir.cross(delta)/maxf(1,delta.length_squared()))
		car.command(car.speed_mps<30,car.speed_mps>31,steer>car.steer+.001,steer<car.steer-.001,false)
		if i>45 and car.surface!="asphalt": dirt+=1
	frames.sort()
	var distance := initial.distance_to(car.position)
	print(root.size," displacement ",distance," m dirt ",dirt," p50/p95/p99/max ms ",[frames[749],frames[1424],frames[1484],frames[-1]])
	quit(int(distance<450 or dirt>0))
