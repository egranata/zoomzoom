extends SceneTree

const Conditions = preload("res://conditions.gd")
const Geo = preload("res://places/geo.gd")
var game
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func key(code:Key):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._input(event)

func pick(host:Node,id:String,index:int):
	var button = host.find_child(id,true,false)
	button.select(index)
	button.item_selected.emit(index)

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	var sim = Conditions.new()
	for pair in [[-49.25,22.75],[24.,0.],[72.25,.25],[-1e-18,0.]]:
		sim.set_hour(pair[0])
		verify(sim.hour==pair[1] and Conditions.valid(sim.snapshot()),"wrap "+str(pair[0])+" got "+str(sim.hour))
	for latitude in [-75.,0.,46.,80.]:
		sim.latitude = latitude
		sim.set_hour(12.)
		var noon = sim.daylight
		sim.set_hour(0.)
		verify(noon>.8 and sim.daylight<.1,"solar envelope")
	for rate in [0,1,10,60,600]:
		sim.rate = rate
		sim.set_hour(23.975)
		for tick in 600: sim.advance(1./60.)
		var expected = fposmod(23.975+10.*rate/3600.,24.)
		verify(absf(sim.hour-expected)<1e-9,"rate "+str(rate))
		var snapshot = sim.snapshot()
		for invalid in [-5.,0.,INF,NAN]: sim.advance(invalid)
		for invalid in [INF,NAN]: sim.set_hour(invalid)
		verify(sim.snapshot()==snapshot,"invalid input")
	for bad in [null,42,{},{"hour":1.,"rate":4},{"hour":24.,"rate":1},{"hour":NAN,"rate":0}]:
		verify(not Conditions.valid(bad),"malformed state")
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var menu = game.menu
	for apply in [false,true]:
		menu.conditions_panel()
		var panel = menu.planner
		pick(panel,"Hour",23)
		pick(panel,"Rate",4)
		panel.find_child("Apply" if apply else "Cancel",true,false).pressed.emit()
		verify(menu.options.hour==(23 if apply else 14) and Geo.prefs().options.rate==(600 if apply else 1),"apply/cancel")
	menu.options.traffic = 0
	menu.start_place(Geo.places()[18])
	for i in 45: await physics_frame
	var clock = game.conditions
	verify(clock.hour>23.1 and clock.daylight<.01 and clock.sun.light_energy==0,"mapped night")
	key(KEY_ESCAPE)
	var before = clock.hour
	for i in 8: await physics_frame
	verify(before==clock.hour,"paused time drift")
	pick(game.traffic_panel,"Rate",0)
	pick(game.traffic_panel,"Hour",12)
	verify(clock.sun.light_energy>.8 and clock.clock.text.begins_with("12:00"),"noon")
	clock.set_hour(12.375)
	var save = game.traffic_panel.find_child("Checkpoint",true,false)
	save.pressed.emit()
	verify(save.disabled,"checkpoint")
	pick(game.traffic_panel,"Rate",3)
	pick(game.traffic_panel,"Hour",4)
	key(KEY_ESCAPE)
	verify(game.menu.options.rate==60 and game.menu.options.hour==4,"pause persistence")
	game.menu.show_trips()
	var panel = game.menu.planner
	panel.select(0)
	var source = panel.store.reopen(panel.selected)
	var legacy = source.duplicate(true)
	legacy.drive.environment = "clear"
	verify(panel.store._publish(legacy).ok,"legacy fixture")
	panel.start()
	for i in 10: await physics_frame
	verify(game.conditions.rate==0 and game.conditions.hour==12.375,"fractional time restore")
	game.show_menu()
	await process_frame
	game.menu.show_trips()
	panel = game.menu.planner
	for i in panel.ids.size():
		if panel.store.reopen(panel.ids[i]).drive.environment is String:
			panel.select(i)
			break
	panel.start()
	for i in 10: await physics_frame
	key(KEY_ESCAPE)
	var rate = game.traffic_panel.find_child("Rate",true,false)
	verify(game.conditions.hour==14 and game.conditions.rate==0 and rate.selected==0,"legacy display rate "+str(rate.selected))
	print("Time review failures ",failed)
	quit(int(failed))
