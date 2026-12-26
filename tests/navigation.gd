extends SceneTree
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()
func fail(reason):
	printerr("FAIL ",reason)
	quit(1)
func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var args := OS.get_cmdline_user_args()
	if "--capture-gps" in args:
		while Time.get_ticks_msec()<5500: await process_frame
	var crossing := "--cross" in args
	var city := "--missoula" in args
	var desert := "--elko" in args
	var inbound := "--return" in args
	var origin:Dictionary = Geo.region(200).origin
	var point:Dictionary = Geo.unproject(origin,Vector2(-1475,-12481)) if crossing else Geo.places()[0]
	if city: point = Geo.places()[18]
	if desert: point = Geo.places()[9]
	if inbound: point = Geo.unproject(origin,Vector2(-1476,-12570))
	game.menu.options.photo = false
	game.menu.start_place(point)
	var limit := Time.get_ticks_msec()+15000
	while paused and Time.get_ticks_msec()<limit: await process_frame
	var gps = game.gps
	for i in 3: await process_frame
	gps.launch.pressed.emit()
	if not paused or not gps.panel.visible: return fail("GPS did not open")
	if city: gps.picker.address.text = "Beartracks Bridge"
	elif desert: gps.picker.address.text = "Downtown Elko"
	elif inbound: gps.picker.fill(Geo.unproject(origin,Vector2(-1475,-12481)))
	elif crossing:
		gps.picker.fill(Geo.unproject(origin,Vector2(-1476,-12570)))
	else: gps.picker.address.text = "Space Needle"
	gps.picker.go.pressed.emit()
	if gps.prepare.visible: gps.load_missing()
	var start := Time.get_ticks_msec()
	while gps.worker or gps.preparing:
		await process_frame
		if Time.get_ticks_msec()-start>20000: return fail("timeout")
	if not gps.pending: return fail(gps.note.text+" "+gps.picker.notice.text)
	print(gps.note.text," time ",Time.get_ticks_msec()-start)
	if "--capture-gps" in args:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/gps.png")
	gps.begin.pressed.emit()
	if paused or not gps.route or game.street_map.route.size()<2: return fail("no guidance")
	print(gps.guidance.text)
	if crossing:
		game.car.recover_at(Transform3D(Basis(Vector3.UP,PI if inbound else 0.),game.car.start_transform.origin))
		for i in 1050:
			game.pressed = "W" if game.car.speed_mps<12 else ""
			await physics_frame
			if paused: return fail("blocked")
			if not gps.destination: break
		if gps.destination or game.generator().attempts: return fail(str(game.car.position)+" "+gps.guidance.text)
		print(gps.guidance.text," trip ",game.street_map.trip_metres)
	else:
		gps.open()
		gps.cancel.pressed.emit()
		if paused or gps.route or game.street_map.route: return fail("cancel")
	print("PASS GPS")
	quit()
