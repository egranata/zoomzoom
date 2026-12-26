extends "m310_ui.gd"

func run():
	if not Geo.offline() or not OS.get_environment("REVIEW_TMP"): quit(2); return
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	var resume:bool="resume" in OS.get_cmdline_user_args()
	var deadline:=Time.get_ticks_msec()+90000
	if resume:
		game.menu.show_trips()
		game.menu.planner.select(0)
		game.menu.planner.start()
	else:
		game.menu.options.photo=false
		game.menu.start_place(Geo.coordinates("43.615","-116.2023"))
	while paused and Time.get_ticks_msec()<deadline: await process_frame
	for i in 10: await physics_frame
	menu=game.gps
	if not resume:
		menu.open()
		menu.picker.fill(Geo.coordinates("43.619","-116.394"))
		menu.picker.submit()
		for m in 3:
			if menu.prepare.visible: menu.load_missing()
			while (menu.preparing or menu.worker) and Time.get_ticks_msec()<deadline: await process_frame
			if menu.pending: break
		print("Preview ",menu.note.text)
		if not menu.pending: quit(1); return
		menu.save_trip()
		menu.accept()
	print("Resume ",resume," loaded ",game.generator().tiles.size()," roads ",menu.drive.roads.size()," route ",menu.remaining)
	menu.plan(menu.destination,true)
	while menu.worker and Time.get_ticks_msec()<deadline: await process_frame
	print("Recalculated ",menu.reroutes," ",menu.guidance.text)
	check(menu.reroutes==1 and not game.generator().attempts,"recalculation with all pinned tiles")
	quit(int(errors>0))
