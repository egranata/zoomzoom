extends SceneTree

const Geo = preload("res://places/geo.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	var stats = preload("res://frame_stats.gd")
	verify(stats.summary(PackedFloat64Array())=={},"empty")
	verify(stats.summary(PackedFloat64Array([NAN,INF,-INF,-.001]))=={},"only invalid")
	verify(stats.summary(PackedFloat64Array([0.])).worst==0.,"zero")
	var sample := PackedFloat64Array([50.,50.001,50.,49.99,INF,-1.,NAN])
	verify(stats.summary(sample)=={"count":4,"median":50.,"p95":50.001,"p99":50.001,"worst":50.001,"hitches":1},"boundary")
	var rank := PackedFloat64Array()
	for i in 101: rank.append((i*7)%101)
	var original := rank.duplicate()
	verify(stats.summary(rank)=={"count":101,"median":50.,"p95":95.,"p99":99.,"worst":100.,"hitches":50} and rank==original,"unsorted ranks")
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.merge({"traffic":0 if "--quiet-streets" in OS.get_cmdline_user_args() else 3,"pedestrians":true,"model":1},true)
	game.menu.start_place(Geo.places()[2])
	var zone = game.district
	var start = zone.last_focus
	verify(zone.seattle and zone.available(start) and not paused,"Seattle start unavailable")
	var backlog = zone.pending.size()
	verify(backlog>0,"no build pressure")
	var times := PackedFloat64Array()
	var peak := 0
	var largest := 0
	var slow := 0
	var actors := 0
	var walkers := 0
	var prior := Time.get_ticks_usec()
	for tick in 480:
		if tick==9:
			var snapshot = zone.pending.duplicate()
			paused = true
			for i in 8: await process_frame
			verify(zone.pending==snapshot,"queue changed while paused")
			paused = false
			prior = Time.get_ticks_usec()
		if tick==35:
			zone.trim_memory()
			for cell in zone.pending:
				verify(zone.tile_center(cell).distance_to(zone.last_focus)<=750.,"pressure eviction")
		if tick==68:
			zone.pressure_until = 0
			zone.focus(start+Vector2(70,0))
			zone.focus(start)
		if tick==90 or tick==180:
			game.pressed = "C"
		if tick<85: game.pressed += "W"
		else: game.pressed += "X"
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now-prior)*.001)
		prior = now
		peak = maxi(peak,zone.pending.size())
		actors = maxi(actors,game.traffic.cars.size())
		walkers = maxi(walkers,game.pedestrians.walkers.size())
		largest = maxi(largest,zone.resident.size())
		if times[-1]>50:
			slow += 1
			print("Hitch tick ",tick," ms ",times[-1]," backlog ",zone.pending.size())
		verify(not paused and game.running and zone.available(zone.last_focus),"coverage loss "+str(tick))
		for cell in zone.tile_offsets:
			verify(zone.resident.has(cell) and zone.unbuilt.has(cell),"orphan partial tile")
	verify(game.car.surface=="asphalt" and ((actors==0 and walkers==0) if "--quiet-streets" in OS.get_cmdline_user_args() else (actors>0 and walkers>0)),"physical stress sample")
	verify(zone.stream.attempts==0,"provider requests")
	print("Initial backlog ",backlog," peak ",peak," remaining ",zone.pending.size()," resident peak ",largest," partial ",zone.tile_offsets.size()," cars ",actors," walkers ",walkers," >50ms ",slow," distribution ",stats.summary(times))
	for i in 1900:
		if not zone.pending: break
		await process_frame
	verify(zone.pending.is_empty() and zone.tile_offsets.is_empty(),"unfinished background work")
	print("Drained ",zone.resident.size()," tiles recorded ",zone.tile_usec.size()," completed, partial ",zone.partial_usec.size())
	quit(int(failed))
