extends SceneTree
const Geo=preload("res://places/geo.gd")
func _initialize(): run.call_deferred()
func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/m5-review"):
		quit(2)
		return
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.photo=true
	game.menu.picker.online.button_pressed=false
	game.menu.start_place(Geo.coordinates("48.1944337","-106.6301787"))
	var gen=game.generator()
	while paused and not gen.failure: await process_frame
	if gen.failure:
		printerr(gen.failure)
		quit(1)
		return
	var moved:=false
	var poses:={}
	var walk:="--walk" in OS.get_cmdline_user_args()
	var people:=0
	for i in 660:
		await physics_frame
		for c in game.traffic.cars:
			if c.id not in poses: poses[c.id]=c.at
			if c.at.distance_to(poses[c.id])>20.: moved=true
		if walk: people=maxi(people,game.pedestrians.walkers.size())
	print("Generated Glasgow active cars ",poses.size()," moved ",moved," walkers ",people," provider requests ",gen.attempts)
	quit(int(not moved or gen.attempts or (walk and not people)))
