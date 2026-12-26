extends "m310_ui.gd"
const Saved=preload("res://places/saved_trips.gd")
const Source=preload("res://highway_stream.gd")

func run():
	if not Geo.offline() or not OS.get_environment("REVIEW_TMP"): quit(2); return
	var store=Saved.new(Source.new(true,false))
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	menu=game.menu
	var deadline:=Time.get_ticks_msec()+30000
	if "resume" in OS.get_cmdline_user_args():
		await click("SavedTrips")
		var panel=menu.planner
		var saved:Dictionary=store.reopen(panel.ids[0])
		panel.list.item_selected.emit(0)
		await click("Drive")
		while paused and Time.get_ticks_msec()<deadline: await process_frame
		for i in 100: await physics_frame
		print("Reopened ",game.car.map_position," versus ",saved.start.origin," frame ",game.car.map_origin," ",game.car.surface," paused ",paused," ",game.gps.guidance.text)
		check(not paused and game.car.surface=="asphalt","replay stalled")
		check(game.car.map_position.distance_to(saved.start.origin)<1,"wrong spawn")
		check(game.gps.destination==saved.destination and not game.gps.reroutes and game.gps.remaining>100,"lost route")
		check(not game.generator().attempts and not game.district.stream.attempts,"network")
		quit(int(errors>0)); return
	menu.options.photo=false
	menu.start_place(Geo.places()[10])
	for i in 8: await physics_frame
	menu=game.gps
	menu.open()
	type_into(menu.picker.address,"Jackpot, NV")
	menu.picker.submit()
	var path:PackedVector2Array=menu.trip_path.points
	menu.close()
	paused=true
	var gen=game.generator()
	var pos:=path[464]
	var facing:=pos.direction_to(path[465])
	var target:=pos+facing*300
	gen.focus(pos,true)
	while not gen.available(pos) and Time.get_ticks_msec()<deadline: await process_frame
	if not gen.available(pos): printerr(gen.failure); quit(1); return
	game.car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-facing.x,-facing.y)),Vector3(pos.x,gen.elevation(pos.x,pos.y)+.66,pos.y)))
	paused=false
	for i in 45: await physics_frame
	print("Origin ",game.car.map_position," frame ",game.car.map_origin," target ",target," surface ",game.car.surface)
	check(game.car.map_origin.length()>65536,"did not rebase")
	menu.open()
	menu.picker.fill(Geo.unproject(game.district.data.origin,target))
	menu.picker.submit()
	for i in 3:
		if menu.prepare.visible: menu.load_missing()
		while (menu.preparing or menu.worker) and Time.get_ticks_msec()<deadline: await process_frame
		if menu.pending: break
	print("Preview ",menu.note.text)
	if not menu.pending: quit(1); return
	await click("SaveTrip")
	print(menu.note.text)
	check(menu.save.disabled and store.state().saved.size()==1,"save failed")
	quit(int(errors>0))
