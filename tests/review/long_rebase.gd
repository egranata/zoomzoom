extends "drive_cache.gd"

func cross(x:float,direction:float):
	var car=game.car
	var z:float=gen.span*.5
	var index:=floori(x/gen.span)
	fixture(index)
	var k:=HOME+Vector2i.RIGHT*index
	var job=preload("res://live/job.gd").new()
	job.stream=gen.cache
	var tile=job.run(k,gen.settings,gen.base(k))
	gen.mount(k,tile)
	var pose:=Transform3D(Basis(Vector3.UP,-PI*.5*direction),Vector3(x,.67,z))
	car.recover_at(pose)
	for i in 60: await physics_frame
	check(car.map_position.distance_to(pose.origin)<1,"setup location")
	check(car.surface=="asphalt","setup surface")
	var prior:Vector3=car.map_position
	var speed:float=car.linear_velocity.length()
	var shifts:=0
	var worst:=0.
	var jump:=0.
	var air:=0
	var trip:float=game.street_map.trip_metres
	for i in 430:
		game.pressed="W"
		var frame:Vector3=car.map_origin
		await physics_frame
		if paused: break
		if frame!=car.map_origin:
			shifts+=1
			print("Shift ",frame," -> ",car.map_origin," speed ",speed," -> ",car.linear_velocity.length())
			check(speed>5 and speed*0.95<car.linear_velocity.length(),"velocity lost")
		if car.surface!="asphalt": air+=1
		var speed_now:float=car.linear_velocity.length()
		jump=maxf(jump,absf(speed-speed_now))
		worst=maxf(worst,prior.distance_to(car.map_position))
		speed=speed_now
		prior=car.map_position
		if shifts and absf(car.map_position.x)>16420: break
	print("End ",car.map_position," local ",car.position," max step ",worst," peak delta speed ",jump," non-asphalt ",air," trip ",game.street_map.trip_metres-trip)
	check(shifts==1 and not paused and not air and worst<.55 and jump<.3,"rebase instability")
	check(absf(game.street_map.trip_metres-trip-absf(car.map_position.x-x))<2,"odometer")
	check(menu.position2().distance_to(gen.driver_point())<.15 and absf(menu.position2().x-car.map_position.x)<.1,"GPS streaming mismatch")
	check(car.safe_poses.size()>0 and car.safe_poses.back().origin.distance_to(car.map_position)<6,"rollover records local pose")
	check(game.mapped_stop.origin.distance_to(car.map_position)<14,"backtracking pose")
	var safe:Transform3D=car.safe_poses.back()
	car.recover_at(safe)
	for i in 55: await physics_frame
	check(car.surface=="asphalt" and car.map_position.distance_to(safe.origin)<.5,"recovery applied shift twice")
	for i in 90:
		game.pressed="R" if i<65 else ""
		await physics_frame
	print("Return ",car.map_position," origin ",car.map_origin)
	check(not paused and car.surface=="asphalt" and car.map_position.distance_to(car.start_transform.origin)<1,"R missed original spawn")

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/long-review"):
		quit(1)
		return
	await launch_fixture()
	gen.set_process(false)
	await cross(-16350,-1.)
	await cross(16350,1.)
	await recovery_window()
	print("Rebase failures ",errors)
	quit(int(errors>0))

func recovery_window():
	var car=game.car
	var start:Vector3=car.map_position
	var destination:Vector2=Vector2(18.5,.5)*gen.span
	var key:Vector2i=gen.cell(destination)
	fixture(18)
	paused=true
	gen.set_process(true)
	gen.focus(destination,true)
	var deadline:=Time.get_ticks_msec()+6000
	while not gen.available(destination) and Time.get_ticks_msec()<deadline: await process_frame
	check(gen.available(destination) and gen.tiles.has(HOME) and not gen.thread,"could not force-load recovery target")
	var target:=Transform3D(Basis(Vector3.UP,-PI/2),Vector3(destination.x,.66,destination.y))
	car.recover_at(target)
	# Recreate an idle update scheduled between the reset request and physics.
	for i in 3:
		gen.next_update=0
		gen._process(.016)
		check(car.reset_pending and car.map_position==start and gen.tiles.has(key),"pending reset lost destination")
	print("During reset ",gen.tiles.keys()," from ",start," destination ",destination)
	paused=false
	for i in 35: await physics_frame
	check(car.map_position.distance_to(target.origin)<1 and not paused and car.surface=="asphalt","landing after delayed integration")
	gen.next_update=0
	gen._process(.016)
	check(gen.tiles.has(key) and not gen.tiles.has(HOME),"eviction did not resume at new pose")
	for i in 65:
		game.pressed="R"
		await physics_frame
	deadline=Time.get_ticks_msec()+6000
	while (paused or car.reset_pending or not gen.tiles.has(HOME)) and Time.get_ticks_msec()<deadline: await process_frame
	for i in 40: await physics_frame
	print("Recovery from remote tile ",car.map_position," tiles ",gen.tiles.keys())
	check(not paused and not car.reset_pending and car.map_position.distance_to(start)<1 and car.surface=="asphalt" and gen.attempts==0,"evicted home did not reload")
