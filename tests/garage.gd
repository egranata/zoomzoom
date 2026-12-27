extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in [2,1,0]:
		game.menu.garage_button.pressed.emit()
		var panel = game.menu.planner
		panel.get_node("abs_enabled").button_pressed = i==0
		panel.find_child("Select"+str(i),true,false).pressed.emit()
		game.menu.launch(-1)
		await physics_frame
		assert(game.car.model==i and game.compact.model==i and game.compact.wheels.size()==4)
		assert(game.car.abs_enabled==(i==0))
		game.show_menu()
		assert(game.menu.options.model==i)
		await process_frame
	print("PASS garage")
	quit()
