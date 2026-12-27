extends SceneTree

func _initialize(): run.call_deferred()

func run():
	var failed := false
	for start in [0,103,200]:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		game.menu.options.merge({"unlimited":false,"damage":true,"traffic":2},true)
		game.menu.start_place(preload("res://places/geo.gd").places()[{0:18,103:10,200:0}[start]])
		for i in 25: await physics_frame
		var car = game.car
		var other = game.traffic.cars[0]
		var axis:Vector3 = other.axis()
		car.transform = Transform3D(other.basis,other.at-axis*12.)
		car.linear_velocity = axis*46.
		for i in 60:
			await physics_frame
			if other.crash>0.: break
		print(start," crash ",other.crash," damage ",car.damage," other ",other.damage," speed ",car.linear_velocity.length())
		if car.damage<1. or other.damage<1. or car.has_power: failed = true
		car.recover()
		for i in 90:
			game.pressed = "X"
			await physics_frame
		car.fuel_l = 0.
		game.pressed = "TX"
		for i in 90:
			await physics_frame
			game.pressed = "X"
		print("Tow ",game.service_note," ",car.map_position," pump ",game.at_pump()," damage ",car.damage)
		if not game.at_pump() or car.damage!=0. or paused: failed = true
		for i in 60:
			game.pressed = "FX"
			await physics_frame
		print("paused ",paused," fuel ",car.fuel_l," block ",game.blocked_at)
		if car.fuel_l<5.: failed = true
		game.free()
		paused = false
		await process_frame
	print("Roadside failures ",failed)
	quit(int(failed))
