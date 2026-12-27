extends SceneTree
const Weather = preload("res://weather.gd")
const Car = preload("res://car.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func model():
	var sky = Weather.new()
	sky.setup({"weather":0})
	sky.set_target(2)
	sky.advance(12.)
	verify(sky.wetness>0 and sky.wetness<sky.rain,"instant film")
	sky.advance(30.)
	verify(sky.wetness==1.,"unsaturated")
	sky.set_target(1)
	sky.advance(32.)
	verify(sky.rain==0. and sky.wetness>.5 and sky.wetness<1,"residual film")
	var state = sky.snapshot()
	for f in [-.0001,1.00001,INF,NAN,"wet"]:
		var bad = state.duplicate()
		bad.wetness = f
		verify(not Weather.valid(bad),"invalid film")
	var restored = Weather.new()
	restored.restore(state)
	verify(restored.wetness==sky.wetness,"snapshot")
	sky.advance(30.)
	for tick in 1800: restored.advance(1./60.)
	verify(absf(restored.wetness-sky.wetness)<.001,"drying after restore")
	print("after 62s overcast ",sky.wetness)
	sky.advance(120.)
	verify(sky.wetness==0.,"failed to dry")
	state.erase("wetness")
	restored.restore(state)
	verify(Weather.valid(state) and restored.wetness==0.,"legacy")

func run():
	if "--menu" not in OS.get_cmdline_user_args() or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	model()
	var cars := []
	for dirt in [false,true]:
		var body := StaticBody3D.new()
		body.position = Vector3(40 if not dirt else 150,-.5,0)
		body.set_meta("surface","dirt" if dirt else "asphalt")
		var shape := CollisionShape3D.new()
		var slab := BoxShape3D.new()
		slab.size = Vector3(100,1,350)
		shape.shape = slab
		body.add_child(shape)
		root.add_child(body)
		for index in 3:
			for wet in [0.,.5,1.]:
				var car = Car.new()
				car.configure(index)
				car.wetness = wet
				car.position = Vector3(body.position.x+(cars.size()%9-4)*10,.55,0.)
				root.add_child(car)
				cars.append(car)
	for tick in 50: await physics_frame
	for car in cars:
		car.linear_velocity = Vector3.FORWARD*26.8224
	await physics_frame
	for car in cars:
		car.command(false,true,false,false,false)
	for tick in 520: await physics_frame
	for i in range(0,18,3):
		var dist := []
		for car in cars.slice(i,i+3):
			dist.append(-car.position.z)
			verify(absf(car.speed_mps)<.1 and car.surface==("asphalt" if i<9 else "dirt"),"braking")
		print(cars[i].surface," ",cars[i].model," distances ",dist)
		verify(dist[0]<dist[1] and dist[1]<dist[2],"monotone stopping")
	var game = {"car":cars[0],"traffic":null}
	var spray = preload("res://spray.gd").new()
	root.add_child(spray)
	for car in [cars[2],cars[11]]:
		game.car = car
		for speed in [5.,6.,-7.,0.]:
			car.speed_mps = speed
			spray.sync(game)
			verify(spray.plumes[0].emitting==(absf(speed)>5),"spray speed")
			if absf(speed)>5:
				verify((spray.plumes[0].position-car.position).z*speed>0,"leading spray")
		car.speed_mps = 8.
		car.surface = "air"
		spray.sync(game)
		verify(not spray.plumes[0].emitting,"air spray")
	var ai := []
	game.traffic = {"cars":ai}
	for i in 7:
		var c = preload("res://traffic/vehicle.gd").new()
		c.setup(i)
		c.at = game.car.map_position+Vector3.RIGHT*(i+5)
		c.speed = 23.
		ai.append(c)
	spray.sync(game)
	verify(spray.plumes.filter(func(p): return p.emitting).size()==10,"AI pool cap")
	var p0 = spray.plumes[0].position
	var shift := Vector3(8192,0,-8192)
	game.car.map_origin += shift
	game.car.position -= shift
	spray.sync(game)
	verify((spray.plumes[0].position+shift).distance_to(p0)<.01,"spray rebase")
	for c in ai: c.free()
	ai.clear()
	spray.sync(game)
	verify(spray.plumes.all(func(p):return not p.emitting),"traffic toggle")
	var scene = preload("res://main.tscn").instantiate()
	root.add_child(scene)
	scene.menu.options.merge({"weather":2,"model":2},true)
	scene.menu.launch(-1)
	for i in 100:
		scene.pressed = "W"
		await physics_frame
	verify(scene.spray.plumes[0].emitting and scene.practice.road_material.roughness<.5,"real track spray")
	paused = true
	for i in 3: await process_frame
	verify(not scene.spray.plumes[0].can_process(),"spray keeps processing in pause")
	paused = false
	scene.conditions.weather.set_target(0)
	scene.conditions.weather.advance(150.)
	for i in 5: await physics_frame
	verify(not scene.spray.plumes[0].emitting and scene.practice.road_material.roughness>.9,"track dry")
	print("Wet surface failures ",failed)
	quit(int(failed))
