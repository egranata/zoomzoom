extends SceneTree

func _initialize():
	run.call_deferred()

func point(row: Array) -> Vector2:
	return Vector2(row[0],row[1])

func fail(reason: String):
	printerr("FAILED ",reason)
	quit(1)

func percentiles(values: PackedInt64Array) -> Array:
	values.sort()
	var result := []
	for fraction in [.5,.95,.99,1.]:
		result.append(values[ceili(values.size()*fraction)-1])
	return result

func run():
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[-1]))
	var path: Array = fixture.route
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var car = game.car
	var district = game.district
	var stream = district.stream
	var previous := Vector2(car.position.x,car.position.z)
	var i := 1
	var stops := 0
	var dirt := 0
	var air := 0
	var worst := 0.
	var phase := ""
	var peak_tiles := 0
	var peak_bands := 0
	var start := Time.get_ticks_msec()
	var last := 0
	var samples := []
	var peak_memory := 0
	var landmarks := {}
	var residency := []
	var max_step := 0.
	# Allow two physics steps across a desktop focus transition in a
	# multi-tick rendered frame. Headless runs retain the one-metre limit.
	var step_limit := 1. if DisplayServer.get_name()=="headless" else 1.2
	for tick in 230000:
		await physics_frame
		var p := Vector2(car.position.x,car.position.z)
		if paused or car.reset_pending or p.distance_to(previous)>step_limit or not district.available(p) or not game.street_map.inside(p):
			return fail("interruption at %s from %s tick %d" % [p,previous,tick])
		max_step = maxf(max_step,p.distance_to(previous))
		previous = p
		while i<path.size()-1 and (p-point(path[i])).dot(point(path[i])-point(path[i-1]))>0:
			i+=1
			last = tick
		var near := Geometry2D.get_closest_point_to_segment(p,point(path[i-1]),point(path[i]))
		var error := p.distance_to(near)
		var s: float = path[i][5]-near.distance_to(point(path[i]))
		worst = maxf(worst,error)
		if error>5 or tick-last>600:
			return fail("lost %s at %s speed %.2f offset %.2f station %.1f" % [phase,p,car.speed_mps,error,s])
		if phase!=path[i][4] or tick%10000==0:
			residency.append([tick,OS.get_static_memory_usage(),district.resident.size(),stream.active.size()])
			for node in district.roads.get_children():
				if str(node.name).begins_with("Stop_") or str(node.name).begins_with("Direction_"):
					if landmarks.has(node.name) and landmarks[node.name]!=node.position:
						return fail("moved landmark %s" % node.name)
					landmarks[node.name] = node.position
			phase = path[i][4]
			print(tick," ",phase," ",p," speed ",car.speed_mps," surface ",car.surface," seconds ",(Time.get_ticks_msec()-start)*.001)
		if tick%60==0:
			peak_memory = maxi(peak_memory,OS.get_static_memory_usage())
			samples.append([p.x,p.y,car.position.y,car.speed_mps])
		peak_tiles = maxi(peak_tiles,district.resident.size())
		peak_bands = maxi(peak_bands,stream.active.size())
		if tick>30:
			for wheel in car.wheel_data:
				if wheel.surface=="air": air+=1
			if car.surface=="dirt":
				if phase=="terrain": dirt+=1
				elif phase not in ["north","unpaved","gravel_return","south"]:
					return fail("unexpected dirt %s %s at %.2f" % [phase,p,s])
		if p.distance_to(point(path[-1]))<12:
			var distance: float = game.street_map.trip_metres
			if not landmarks.has("Stop_13981313758"): return fail("no stop sign at Elburz")
			if dirt<120 or stops<60 or distance<97000 or air or stream.stats.failed:
				return fail("distance %.1f dirt %d stop %d wheel misses %d" % [distance,dirt,stops,air])
			stream.close()
			print("RESULT ",JSON.stringify({"distance":distance,"dirt_ticks":dirt,"wheel_misses":air,
				"landmarks":landmarks,"residency":residency,"step":max_step,"worst":worst,"ticks":tick,"tiles":peak_tiles,"bands":peak_bands,"samples":samples,
				"stream":stream.stats,"attempts":stream.attempts,"memory":peak_memory,
				"tile_count":district.tile_usec.size(),"build_us":percentiles(district.tile_usec),
				"mount_us":percentiles(stream.activation_usec),"seconds":(Time.get_ticks_msec()-start)*.001}))
			quit()
			return
		var speed: float = path[i][2]
		var remaining: float = fixture.marks.stop-s
		var keys := ""
		if stops<60 and remaining<45:
			if remaining<2.25: return fail("missed stop")
			speed = minf(speed,sqrt(5*maxf(0.,remaining-2.8)))
			if remaining<3. and absf(car.speed_mps)<.15: stops+=1
		if speed==0.: keys="SX"
		elif car.speed_mps<speed: keys="W"
		elif car.speed_mps>speed+.35: keys="S"
		var j := i
		var look := clampf(car.speed_mps*.9,6.,26.)
		while j<path.size()-1 and path[j][5]<s+look: j+=1
		var target := point(path[j])
		var dir := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var aim := target-p-near.direction_to(target).orthogonal()*float(path[j][3])+dir*1.33
		var steer := -atan(5.32*dir.cross(aim)/maxf(1,aim.length_squared()))
		if steer>car.steer+.001: keys+="A"
		if steer<car.steer-.001: keys+="D"
		game.pressed = keys
	fail("timeout")
