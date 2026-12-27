extends SceneTree

const Geo = preload("res://places/geo.gd")
var game
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func drive(keys:String,count:int):
	for tick in count:
		game.pressed = keys
		await physics_frame

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	verify(game.menu.options.unlimited,"default unlimited")
	for model in [2,0,1]:
		game.menu.garage_button.pressed.emit()
		var panel = game.menu.planner
		panel.get_node("unlimited").button_pressed = false
		panel.get_node("Tank").value = model*11
		panel.find_child("Select"+str(model),true,false).pressed.emit()
		game.menu.launch(-1)
		var car = game.car
		verify(is_equal_approx(car.fuel_l,car.capacity_l*model*.11),"start level")
		await drive("",50)
		verify(game.at_pump(),"track start")
		car.map_origin = Vector3.UP*2
		verify(not game.at_pump(),"wrong deck")
		car.map_origin = Vector3.BACK*6.1
		verify(not game.at_pump(),"outside pump")
		car.map_origin = Vector3.ZERO
		car.fuel_l = .00001
		await drive("W",240)
		print("dry ",model," ",car.fuel_l," ",car.speed_mps," ",car.rpm)
		verify(car.fuel_l==0 and absf(car.speed_mps)<.15 and car.rpm==0,"dry start")
		paused = true
		game.gas_choice.button_pressed = true
		verify(Geo.prefs().options.unlimited and car.has_power,"pause unlimited")
		paused = false
		await drive("W",42)
		verify(car.fuel_l==0 and car.speed_mps>1,"zero tank unlimited")
		game.gas_choice.button_pressed = false
		await drive("F",3)
		verify(not car.cruise_active and car.fuel_l==0,"moving refill")
		car.recover()
		await drive("FX",640)
		verify(car.fuel_l<=car.capacity_l and car.capacity_l-car.fuel_l<.01 and not car.cruise_active,"full cap")
		var full = car.fuel_l
		await drive("W",45)
		await drive("F",3)
		verify(car.cruise_active and car.fuel_l<full,"cruise near pump")
		car.fuel_l = .00001
		await drive("F",10)
		verify(not car.cruise_active and car.fuel_l==0 and car.speed_mps>1,"depletion while cruising")
		print("model ",model," coasting m/s ",car.speed_mps)
		game.show_menu()
		await process_frame
	var fixture := {"heights":[],"roads":[[[.1,.5],[.9,.5],3.,"service","",{},0]],"cover":[],"buildings":[],
		"fuel":[{"point":[.5,.5],"roof":[[.45,.47],[.55,.47],[.55,.53],[.45,.53]],"lane":[[.1,.5],[.9,.5]]}]}
	fixture.heights.resize(65*65)
	fixture.heights.fill(43.)
	var base := Vector2(-1300.,2200.)
	var tile = preload("res://live/mesh.gd").new().build(fixture,200.,base,64*1048576)
	verify(not tile.pumps.is_empty(),"missing generated pumps")
	for p in tile.pumps:
		verify(p.distance_to(base+Vector2(100,100))<12 and absf(tile.pumps[p]-43.07)<.01,"generated pump offset")
	print("Generated pumps ",tile.pumps)
	for row in [[0,-4433.402,-76527.51,11,-13,11,3],[100,458.282,-552.66,-12,18,2,4],[200,-755.92,-345.4,0,9,0,0]]:
		var site = Vector2(row[1],row[2])
		var a = site+Vector2(row[3],row[4])
		var b = site+Vector2(row[5],row[6])
		var dir = a.direction_to(b)
		game.menu.options.merge({"tank":1,"traffic":0,"unlimited":false},true)
		game.menu.start_place(Geo.unproject(Geo.region(row[0]).origin,a))
		var car = game.car
		game.district.focus(a,true)
		car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(a.x,game.district.elevation(a.x,a.y)+.6,a.y)))
		await drive("X",60)
		for i in 460:
			await drive("W" if car.speed_mps<4 else "",1)
			if dir.dot(Vector2(car.map_position.x,car.map_position.z)-a)>a.distance_to(b)-1.: break
		await drive("X",65)
		var old = car.fuel_l
		await drive("FX",60)
		print("Site ",row[0]," pos ",car.map_position," speed ",car.speed_mps," surface ",car.surface," gained ",car.fuel_l-old)
		verify(not paused and game.at_pump() and car.fuel_l-old>6,"approach and fill "+str(row[0]))
		game.show_menu()
		await process_frame
	print("Fuel review failures ",failed)
	quit(int(failed))
