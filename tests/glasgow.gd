extends SceneTree

# Offline regression with four Glasgow aerial tiles in a disposable profile.
# See reports/review-glasgow.md for the cache upgrade and fixture.
const Geo = preload("res://places/geo.gd")

func _initialize(): run.call_deferred()

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var start := Geo.coordinates("48.1944337","-106.6301787")
	var dest := Geo.coordinates("48.1915265","-106.6280947")
	game.menu.options.photo = true
	game.menu.picker.online.button_pressed = false
	game.menu.start_place(start)
	var gen = game.generator()
	while paused and not gen.failure: await process_frame
	if gen.failure:
		printerr(gen.failure)
		quit(1)
		return
	for i in 5: await physics_frame
	var gps = game.gps
	gps.open()
	gps.picker.fill(dest)
	gps.picker.submit()
	for attempt in 2:
		while gps.worker or gps.preparing: await process_frame
		if gps.pending or not gps.prepare.visible: break
		if gps.keys.size()>3:
			printerr("Unexpected download area ",gps.keys)
			quit(1)
			return
		gps.load_missing()
	while gps.worker or gps.preparing: await process_frame
	if not gps.pending or gps.draft.protected.size()!=4:
		printerr(gps.note.text)
		quit(1)
		return
	var route := Curve2D.new()
	for p in gps.pending.points: route.add_point(p)
	print(gps.note.text," ",gps.pending.names)
	if "6th Street" not in gps.pending.names:
		quit(1)
		return
	gps.accept()
	var car = game.car
	var worst := 0.
	var last:Vector3 = car.map_position
	for tick in 25000:
		await physics_frame
		var at:Vector3 = car.map_position
		var p := Vector2(at.x,at.z)
		var s := route.get_closest_offset(p)
		var lateral := p.distance_to(route.sample_baked(s))
		worst = maxf(worst,lateral)
		if paused or car.reset_pending or at.distance_to(last)>1. or lateral>4. or gen.attempts:
			printerr("Interrupted ",at," station ",s," lateral ",lateral," surface ",car.surface)
			quit(1)
			return
		last = at
		if not gps.route:
			print("Arrived at ",at," station ",s," max deviation ",worst)
			quit(int(route.get_baked_length()-s>14. or gps.remaining!=0))
			return
		var heading := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var aim := route.sample_baked(s+5.)-p+heading*.7
		var correction:float = -atan(5.32*heading.cross(aim)/maxf(1.,aim.length_squared()))-car.steer
		var bend := p.direction_to(route.sample_baked(s+17.)).dot(heading)<.98
		var speed := 4. if bend else 8.
		game.pressed = "W" if car.speed_mps<speed else "S" if car.speed_mps>speed+.65 else ""
		if correction>.003: game.pressed+="A"
		if correction<-.003: game.pressed+="D"
	printerr("Stalled at ",last)
	quit(1)
