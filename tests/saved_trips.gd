extends SceneTree

# Run save and reopen as distinct processes in the same disposable XDG_DATA_HOME.
const Geo = preload("res://places/geo.gd")
const Store = preload("res://trip_store.gd")
var args := OS.get_cmdline_user_args()
var game
var generated := "--meridian" in args
var long := "--jackpot" in args

func _initialize(): run.call_deferred()

func fail(reason):
	printerr("FAIL ",reason)
	quit(1)

func picture(name:String) -> bool:
	if "--pictures" not in args: return true
	var folder := OS.get_environment("PICTURES")
	if not folder.is_absolute_path() or not DirAccess.dir_exists_absolute(folder): return false
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(folder.path_join(name+".png"))==OK

func run():
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	if "--pictures" in args:
		while Time.get_ticks_msec()<5500: await process_frame
	if "--reopen" in args:
		await reopen()
		return
	game.menu.picker.online.button_pressed = false
	game.menu.options.photo = false
	game.menu.start_place(Geo.coordinates("43.615","-116.2023") if generated else Geo.places()[10 if long else 0])
	var deadline := Time.get_ticks_msec()+180000
	while paused:
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail("spawn")
	for i in 5: await physics_frame
	var gps = game.gps
	gps.open()
	gps.picker.address.text = "Jackpot, NV" if long else "Space Needle"
	if generated: gps.picker.fill(Geo.coordinates("43.619","-116.394"))
	gps.picker.submit()
	for trial in 4:
		if gps.prepare.visible: gps.prepare.pressed.emit()
		while gps.preparing or gps.worker:
			await process_frame
			if Time.get_ticks_msec()>deadline: return fail("GPS timeout")
			OS.delay_msec(2)
		if gps.pending: break
	if not gps.pending or not gps.save.visible: return fail(gps.note.text)
	if not await picture("save-drive"): return fail("Cannot write save-drive.png to PICTURES")
	gps.save.pressed.emit()
	if not gps.save.disabled: return fail(gps.note.text)
	var store = Store.new(game.generator().cache,false)
	var data:Dictionary = store.state()
	if data.saved.size()!=1: return fail("index")
	if store.set_budget(1).ok: return fail("evicted pins")
	var f := FileAccess.open("user://expected.bin",FileAccess.WRITE)
	var path:Dictionary = gps.pending.duplicate()
	path.erase("roads")
	f.store_var([game.car.map_position,gps.candidate,path])
	f.close()
	gps.begin.pressed.emit()
	if paused or not gps.route: return fail("save blocked normal guidance")
	print("PASS saved ",gps.route.points.size()," points and ",data.saved.values()[0].objects.size()," objects")
	quit()

func reopen():
	game.menu.home.get_node("SavedTrips").pressed.emit()
	var panel = game.menu.planner
	if panel.list.item_count!=1: return fail("missing saved trips")
	panel.list.select(0)
	panel.list.item_selected.emit(0)
	if not await picture("saved-drives"): return fail("Cannot write saved-drives.png to PICTURES")
	panel.drive.pressed.emit()
	if "--broken" in args:
		if game.running or "damaged" not in panel.note.text: return fail("missing object accepted")
		panel.remove.pressed.emit()
		if not panel.confirming or panel.list.item_count!=1: return fail("confirmation missing")
		panel.remove.pressed.emit()
		if panel.list.item_count or panel.store.state().saved: return fail("remove")
		print("PASS damaged trip rejected and removed")
		quit()
		return
	if not game.running: return fail(panel.note.text)
	var deadline := Time.get_ticks_msec()+15000
	while paused:
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail(game.banner.text)
	var f := FileAccess.open("user://expected.bin",FileAccess.READ)
	var expected = f.get_var()
	var gps = game.gps
	if not game.car.start_transform.origin.is_equal_approx(expected[0]): return fail("wrong origin")
	if gps.destination!=expected[1] or gps.route!=expected[2]: return fail("route changed")
	if not gps.guidance.visible or game.street_map.route.size()<2: return fail("missing guidance")
	var gen = game.generator()
	if long or generated:
		var point:Vector2 = gps.route.points[-1]
		paused = true
		gen.focus(point,true)
		while not gen.available(point):
			await process_frame
			if Time.get_ticks_msec()>deadline: return fail("destination "+gen.failure)
	if gen.settings.online or gen.attempts or (not game.live and game.district.stream.attempts): return fail("network")
	print("PASS restored ",gps.destination.label," ",gps.guidance.text)
	quit()
