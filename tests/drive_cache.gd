extends SceneTree

const Geo = preload("res://places/geo.gd")
const Cache = preload("res://places/drive_cache.gd")
var args := OS.get_cmdline_user_args()
func _initialize(): run.call_deferred()
func fail(message):
	printerr("FAIL ",message)
	quit(1)

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var montana := "--montana" in args
	var start:Dictionary = Geo.places()[18] if montana else Geo.coordinates("43.615","-116.2023")
	var dest:Dictionary = Geo.places()[12] if montana else Geo.coordinates("43.602","-116.161")
	if "--meridian" in args: dest = Geo.coordinates("43.619","-116.394")
	game.menu.picker.online.button_pressed = "--online" in args
	game.menu.options.photo = "--aerial" in args
	game.menu.start_place(start)
	var gen = game.generator()
	var gps = game.gps
	var deadline := Time.get_ticks_msec()+180000
	while paused:
		await process_frame
		if gen.failure or Time.get_ticks_msec()>deadline: return fail(gen.failure)
	for i in 5: await physics_frame
	gps.open()
	gps.picker.fill(dest)
	gps.picker.submit()
	for trial in 4:
		while gps.worker or gps.preparing:
			await process_frame
			if Time.get_ticks_msec()>deadline: return fail("timeout")
		print("Offer ",gps.note.text," ",gps.keys," mounted ",gen.tiles.keys()," prepared ",gps.draft.protected.keys())
		if gps.pending: break
		if not gps.prepare.visible or "Retry" in gps.prepare.text: return fail(gps.note.text)
		gps.load_missing()
	if not gps.pending: return fail("No route")
	if montana and gps.pending.length<50000: return fail("short trip")
	if "--meridian" in args and gps.pending.length<15000: return fail("short Meridian trip")
	if not montana and gps.pending.length<3000: return fail("too short")
	for k in Cache.corridor(gen,gps.pending.points):
		if not gps.draft.protected.has(k): return fail("unprotected "+str(k))
	if not montana and gps.draft.protected.size()<=gen.tiles.size(): return fail("no distant tiles cached")
	gps.accept()
	if paused or not gps.route: return fail("no guidance")
	print("Guidance ",gps.guidance.text," bytes ",gen.transferred," attempts ",gen.attempts)
	if not montana and Geo.offline():
		# Exercise the normal streamer after a restart, with only the current
		# neighbourhood mounted. Move focus without teleporting the vehicle.
		var visited := {}
		for point in gps.route.points:
			var key:Vector2i = gen.cell(point)
			if visited.has(key): continue
			visited[key] = true
			paused = true
			gen.focus(point,true)
			var limit := Time.get_ticks_msec()+15000
			while not gen.available(point):
				await process_frame
				if Time.get_ticks_msec()>limit: return fail("unavailable "+str(point)+" "+gen.failure)
		paused = false
		print("Verified route focus ",visited.size()," tiles, resident ",gen.tiles.size())
		if visited.size()<3 or (visited.size()>5 and gen.tiles.size()>=visited.size()): return fail("streaming")
	if Geo.offline() and gen.attempts: return fail("unexpected download")
	gps.open()
	gps.stop()
	if preload("res://trip_store.gd").reservations: return fail("leaked holds")
	print("PASS drive cache")
	quit()
