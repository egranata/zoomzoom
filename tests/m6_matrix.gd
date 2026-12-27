extends SceneTree

const Geo = preload("res://places/geo.gd")
var failures := 0
func check(ok:bool,reason:String):
	if not ok:
		failures += 1
		push_error(reason)

func _initialize(): run.call_deferred()

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var reload := "--reload" in OS.get_cmdline_user_args()
	var seen := {}
	for index in 8:
		var code := index
		if reload:
			game.menu.show_trips()
			var panel = game.menu.planner
			if panel.ids.size()!=8:
				print("Wrong number of saves ",panel.ids.size())
				quit(1)
				return
			panel.select(index)
			panel.start()
			if not game.running:
				print(panel.note.text)
				quit(1)
				return
			code = roundi(game.street_map.trip_metres)-120
			check(game.car.linear_velocity==Vector3.ZERO and not game.gps.route,"stationary free drive")
			check(is_equal_approx(game.car.fuel_l,12.+code),"saved fuel")
			check(game.overhead and not game.show_hints,"view")
		else:
			game.menu.options.merge({"traffic":0 if code&1 else 2,"damage":not (code&2),"unlimited":not (code&4),"model":code%3},true)
			game.menu.start_place(Geo.places()[18])
			for i in 10: await physics_frame
			paused = true
			game.update_hints()
			game.traffic_choice.item_selected.emit(2 if code&1 else 0)
			game.damage_choice.button_pressed = bool(code&2)
			game.gas_choice.button_pressed = bool(code&4)
			game.overhead = true
			game.show_hints = false
			game.street_map.trip_metres = 120.+code
			game.car.fuel_l = 12.+code
			game.car.wear(.34)
			var button:Button = game.traffic_panel.find_child("Checkpoint",true,false)
			button.pressed.emit()
			check(button.disabled,button.text)
			paused = false
		var car = game.car
		seen[code] = true
		check(car.model==code%3 and car.damage_enabled==bool(code&2) and car.unlimited==bool(code&4),"switches")
		check(is_equal_approx(car.damage,.34 if code&2 else 0.),"wear")
		var before:float = car.fuel_l
		for i in 22:
			game.pressed = "W"
			await physics_frame
		check(game.running and not paused,"resume")
		check((car.fuel_l==before)==bool(code&4),"fuel")
		check((not game.traffic.cars.is_empty())==bool(code&1),"traffic")
		check(game.district.roads.elapsed>0,"signals advance")
		print("Reload " if reload else "Saved ",code," errors ",failures)
		game.show_menu()
		await process_frame
	check(seen.size()==8,"distinct combinations")
	quit(int(failures>0))
