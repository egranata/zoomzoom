extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.launch(-1)
	var y:float = game.camera_height
	game.car.position.y += .35
	game.view(.016)
	assert(game.camera_height>y and game.camera_height<y+.3)
	game.car.position.y += 20.
	game.view(.016)
	assert(game.camera_height==game.car.position.y)
	game.overhead = true
	game.view(.016)
	assert(game.camera.position.y-game.car.position.y>22.)
	print("Camera OK")
	quit()
