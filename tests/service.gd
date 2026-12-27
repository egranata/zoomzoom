extends SceneTree

const Geo = preload("res://places/geo.gd")
const SITES = [[0,-8794.191,65977.363],[100,-272.573,-1632.934],[200,-755.92,-345.4]]
func _initialize(): run.call_deferred()

func run():
	var failed := false
	for site in SITES:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		var p := Vector2(site[1],site[2])
		game.menu.options.merge({"traffic":0,"tank":0,"unlimited":false,"model":site[0]/100},true)
		game.menu.start_place(Geo.unproject(Geo.region(site[0]).origin,p))
		game.district.focus(p,true)
		var pose := Transform3D(Basis.IDENTITY,Vector3(p.x,game.district.elevation(p.x,p.y)+.6,p.y))
		game.car.recover_at(pose)
		for i in 90:
			game.pressed = "XW"
			await physics_frame
		print(site," stopped ",game.car.map_position," surface ",game.car.surface," pumps ",game.station_points().size()," near ",game.at_pump())
		if game.car.has_power or not game.at_pump() or game.car.surface!="asphalt": failed = true
		for i in 90:
			game.pressed = "FX"
			await physics_frame
		print("Litres ",game.car.fuel_l)
		if game.car.fuel_l<10.: failed = true
		for i in 85:
			game.pressed = "W"
			await physics_frame
		print("departure m/s ",game.car.speed_mps)
		if game.car.speed_mps<2. or paused: failed = true
		game.free()
		paused = false
		await process_frame
	print("Service failures ",failed)
	quit(int(failed))
