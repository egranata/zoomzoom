extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.hour = 0
	game.menu.launch(-1)
	for expected in [true,true,false,true]:
		for tick in 4: await physics_frame
		assert(game.lighting.enabled==expected and game.compact.lit==expected)
		game.pressed = "L"
	print("Lights OK")
	quit()
