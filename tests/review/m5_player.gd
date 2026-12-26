extends SceneTree
const Geo=preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=2
	game.menu.options.pedestrians=false
	game.menu.start_place(Geo.places()[18])
	for i in 24: await physics_frame
	var lights=game.district.roads
	var t=game.traffic
	lights.elapsed=20.
	# Empty the player's lane and hold automatic arrivals for the
	# violation run. Keep ordinary AI updates and signal logic enabled.
	t.clear()
	t.spawn_timer=100.
	var axis:=Vector2(.89016,-.45566)
	var crossed:=false
	for frame in 1100:
		game.pressed="W"
		await physics_frame
		var pos:Vector3=game.car.map_position
		var here:=Vector2(pos.x,pos.z)
		var distance:=here.dot(axis)
		if paused or game.car.reset_pending or not game.running:
			printerr("interrupted ",frame," ",pos)
			quit(1)
			return
		if distance>=-20.6 and not crossed:
			crossed=true
			print("Player enters ",lights.current[true]," speed ",game.car.speed_mps," at ",here)
			if lights.current[true]!="red" or game.car.speed_mps<15. or absf(axis.cross(here))>10.:
				quit(1)
				return
		if distance>52.:
			print("Exit ",lights.current[true]," speed ",game.car.speed_mps," banner ",game.banner.text)
			quit(int(not crossed or game.car.speed_mps<15. or game.banner.text!=""))
			return
	printerr("Player stopped")
	quit(1)
