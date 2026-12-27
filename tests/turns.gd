extends SceneTree
# Follow each generated central lane using only binary steering and throttle.
# A short lookahead compensates for steering slew. No transform changes en route.
func _initialize():
	run.call_deferred()

func run():
	var m7 := "--conditions" in OS.get_cmdline_user_args()
	var sim := preload("res://conditions.gd").new()
	if m7: load(ProjectSettings.globalize_path("res://").path_join("../tests/conditions7.gd")).configure(sim)
	var city = load("res://missoula.gd").new()
	root.add_child(city)
	var passed := 0
	for c in city.data.connectors:
		if c.junction!=city.data.origin.id: continue
		var path := Curve2D.new()
		for p in c.points: path.add_point(Vector2(p[0],p[1]))
		var first := path.get_point_position(0)
		city.focus(first,true)
		var f := (path.get_point_position(1)-first).normalized()
		var last := path.get_point_position(path.point_count-1)
		var out := (last-path.get_point_position(path.point_count-2)).normalized()
		path.add_point(last+out*10)
		var car = load("res://car.gd").new()
		car.transform = Transform3D(Basis(Vector3.UP,atan2(-f.x,-f.y)),Vector3(first.x,city.elevation(first.x,first.y)+.55,first.y))
		root.add_child(car)
		var deviation := 0.0
		var success := false
		var dirt := 0
		for tick in 1350:
			await physics_frame
			if m7:
				sim.advance(1./60.)
				car.wetness = sim.weather.wetness
			var pos := Vector2(car.position.x,car.position.z)
			var offset := path.get_closest_offset(pos)
			deviation = maxf(deviation,pos.distance_to(path.sample_baked(offset)))
			if tick>5 and car.surface!="asphalt": dirt+=1
			if offset >= path.get_baked_length()-9:
				success = deviation < 2 and dirt==0
				break
			var dir := -Vector2(car.basis.z.x,car.basis.z.z)
			var target := path.sample_baked(offset+4.5)-pos
			var steer := -atan(5.32*sin(dir.angle_to(target))/target.length())
			car.command(car.speed_mps<3.8,false,steer>car.steer+.01,steer<car.steer-.01,false)
		print("PASS" if success else "FAIL"," ",c.from," ",c.turn," ",c.from_lane," max offset %.2f m  dirt ticks %d" % [deviation,dirt])
		passed += int(success)
		car.queue_free()
		await physics_frame
	quit(0 if passed==16 else 1)
