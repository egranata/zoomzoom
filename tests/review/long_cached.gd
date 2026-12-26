extends "m310_ui.gd"

func run():
	if not Geo.offline():
		quit(1)
		return
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.start_place(Geo.places()[10])
	for i in 5: await physics_frame
	menu=game.gps
	picker=menu.picker
	await key(KEY_G)
	type_into(picker.address,"Jackpot, NV")
	await click("Go")
	print("Offline ",menu.note.text)
	if not menu.trip_path:
		printerr("No cached Jackpot guide")
		quit(1)
		return
	check(picker.online.disabled and not menu.request and menu.prepare.visible,"unexpected network request")
	var gen=game.generator()
	var points:PackedVector2Array=menu.trip_path.points
	var expected:={}
	var samples:=0
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		var n:=maxi(1,ceili(a.distance_to(b)))
		for j in range(n+1):
			var p:=a.lerp(b,float(j)/n)
			for dx in [-7,0,7]:
				for dz in [-7,0,7]:
					var q:=p+Vector2(dx,dz)
					if gen.chart.installed(q): continue
					expected[gen.cell(q)]=true
					samples+=1
	print("Required ",expected.size()," probes ",samples," offered ",menu.keys.size())
	for cell in expected:
		check(cell in menu.keys or menu.draft.protected.has(cell),"missing tile "+str(cell))
	await click("Prepare")
	var end:=Time.get_ticks_msec()+75000
	while (menu.worker or menu.preparing or menu.download) and Time.get_ticks_msec()<end: await process_frame
	print("Preview ",menu.note.text)
	check(menu.pending and menu.begin.visible and not menu.request and gen.attempts==0,"cannot replay")
	for cell in expected:
		check(menu.draft.protected.has(cell),"unprotected route tile "+str(cell))
	await click("Navigate")
	check(not paused and menu.route and gen.attempts==0 and not gen.settings.online,"offline navigation")
	await key(KEY_G)
	await click("Cancel")
	check(not menu.route and preload("res://trip_store.gd").reservations.is_empty(),"stale route")
	print("Cached long errors ",errors)
	quit(int(errors>0))
