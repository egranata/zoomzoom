extends SceneTree
const Geo = preload("res://places/geo.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	for index in [18,7,0]:
		var place = Geo.places()[index]
		game.menu.options.merge({"model":int(place.start/100),"traffic":2,"pedestrians":true,"hour":14,"rate":0,"weather":0,"changing":false,"lights":0},true)
		game.menu.start_place(place)
		var coverage_loss := 0
		var off := 0
		var ai := 0
		var speeds := []
		var prev := 0.
		var phases := {}
		for tick in 1250:
			if tick==100: game.conditions.set_hour(0.)
			if tick==205:
				game.conditions.set_hour(14.)
				game.conditions.weather.set_target(2)
			game.pressed = "W" if tick<50 or (tick>=115 and tick<166) or (tick>=557 and tick<606) or (tick>=1130 and tick<1190) else "X"
			if tick%50==10: game.pressed += "C"
			await physics_frame
			if paused or not game.running:
				quit(1)
				return
			if not game.district.available(Vector2(game.car.map_position.x,game.car.map_position.z)): coverage_loss += 1
			if tick>8 and game.car.surface!="asphalt": off += 1
			ai = maxi(ai,game.traffic.cars.size())
			if tick in [48,164,604,1188]: speeds.append(game.car.speed_mps)
			if tick in [50,150,680,1220]:
				print(place.label," t=",tick," hour=",game.conditions.hour," wet=",game.car.wetness," AI pace=",game.traffic.pace)
			if tick>10 and tick<100: phases["day"+str(game.overhead)] = not game.lighting.enabled
			if tick>105 and tick<205: phases["night"+str(game.overhead)] = game.lighting.enabled
			if tick>1170: phases["rain"+str(game.overhead)] = game.lighting.enabled and game.showers.visible
			if game.car.wetness<prev or not game.camera.transform.is_finite():
				verify(false,"unstable wetness or camera")
				break
			prev = game.car.wetness
		print("poses ",phases," speeds ",speeds," off ",off," lost ",coverage_loss," traffic ",ai," distance ",game.street_map.trip_metres)
		verify(coverage_loss==0 and off==0 and ai>0 and game.district.stream.attempts==0,"mapped drive")
		verify(game.car.wetness>.3 and game.traffic.grip<1. and game.traffic.pace<1.,"rain handoff")
		verify(phases.size()==6 and not phases.values().has(false) and speeds.min()>1.,"views and movement")
		game.show_menu()
		await process_frame
	print("Reference spot checks failed ",failed)
	quit(int(failed))
