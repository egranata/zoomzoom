extends SceneTree
const Geo = preload("res://places/geo.gd")
const Bindings = preload("res://bindings.gd")
var failed := false
var game

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func key(code:Key):
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	root.push_input(e,true)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e,true)

func drag():
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	root.push_input(click,true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(320,20)
	motion.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion,true)

func direction():
	var live = preload("res://live/district.gd").new({"lat":44.,"lon":-116.,"quality":0})
	live.wanted = Vector2(500,500)
	for oneway in [-1,0,1]:
		for flip in [false,true]:
			var road := {"id":"a","tags":{"highway":"residential"},"width":6.,"oneway":oneway,
				"forward":int(oneway!=-1),"backward":int(oneway!=1),"points":[[440,500],[550,500]]}
			var fixed = Geo.nearby([road],live.wanted,240.,flip)
			live.settings.reverse_start = flip
			verify(live.choose_start([road]),"live selection")
			var axis := -1 if oneway==-1 or (oneway==0 and flip) else 1
			verify(fixed.direction.x==axis and is_equal_approx(-live.start.basis.z.x,float(axis)),"one-way handling")
			verify(is_equal_approx(live.start.origin.z,fixed.point.y),"prepared and live parity")
			if oneway==0: verify((fixed.point.y-500.)*axis>1.,"lane offset")
	live.free()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists(Geo.FILE) or not Geo.offline():
		quit(2)
		return
	direction()
	for malformed in [{"W":KEY_S},{"G":"G"},{"A":KEY_UP},{"P":KEY_ESCAPE,"W":KEY_ESCAPE}]:
		verify(Bindings.validate(malformed)==Bindings.DEFAULTS,"invalid preferences")
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var at = Geo.unproject(Geo.region(0).origin,Vector2(275.,365.))
	var menu = game.menu
	menu.picker.fill(at)
	menu.conditions_panel()
	await process_frame
	var panel = menu.planner
	panel.keys.W.pressed.emit()
	key(KEY_S)
	verify(panel.capture=="W" and panel.tip.text.contains("Already"),"duplicate")
	key(KEY_ESCAPE)
	verify(menu.planner==panel and panel.capture=="","escape during capture")
	for pair in [["W",KEY_I],["C",KEY_3],["P",KEY_P],["G",KEY_F9],["Hints",KEY_V]]:
		panel.keys[pair[0]].pressed.emit()
		key(pair[1])
		verify(panel.options.bindings[pair[0]]==pair[1],"bind "+pair[0])
	for name in ["large","reduced","ReverseStart"]:
		panel.find_child(name,true,false).button_pressed = true
	for name in ["damping","response"]:
		panel.find_child(name,true,false).item_selected.emit(2)
	panel.find_child("Apply",true,false).pressed.emit()
	verify(Geo.prefs().options.bindings.W==KEY_I and Geo.prefs().options.damping==130,"persistence")
	print("coord preview ",menu.picker.notice.text," ",menu.picker.departure.text)
	verify("Prepared" in menu.picker.departure.text and "14:00" in menu.picker.departure.text,"departure details")
	verify("reverse if two-way" in menu.picker.departure.text,"coordinate preview")
	menu.picker.fill(Geo.places()[18])
	menu.garage_button.pressed.emit()
	menu.planner.find_child("Select1",true,false).pressed.emit()
	verify("preset" in menu.picker.departure.text and "Rally sedan" in menu.picker.notice.text,"preview refresh")
	menu.options.traffic = 0
	menu.start_place(at)
	for i in 12: await physics_frame
	print("actual spawn ",game.car.map_position," heading ",-game.car.basis.z)
	verify(game.car.surface=="asphalt" and -game.car.basis.z.x>.95,"Cloverdale direction")
	verify(is_equal_approx(game.car.response,1.30) and game.cluster.scale.x>1.1,"steering and HUD")
	verify("F9" in game.gps.launch.text and "3" in game.hints.text,"reminder keys")
	key(KEY_F1)
	verify(game.show_hints,"old hints shortcut")
	key(KEY_V)
	verify(not game.show_hints,"new hints shortcut")
	key(KEY_V)
	var map = game.street_map
	var road = {"name":"Test","width":6,"tags":{"highway":"secondary","maxspeed":"70","maxspeed:forward":"40 MPH"},"points":[[900000,0],[900090,0]]}
	var spot := Vector2(900040.,0.)
	for title in ["Test",""]:
		road.name = title
		map.index_ways("mock",[road])
		map.road_label(spot,Vector2.RIGHT)
		verify(map.posted_mph==40,"forward "+title)
		map.road_label(spot,Vector2.LEFT)
		verify(map.posted_mph==43,"converted fallback "+title)
		map.road_label(spot+Vector2.DOWN*9,Vector2.LEFT)
		verify(map.posted_mph==0,"off road")
		map.remove_ways("mock")
	verify(map.posted({"maxspeed":"signals"},true)==0 and map.posted({"maxspeed":"30;50"},false)==0,"unknown speed")
	game.pressed = "Q"
	var flashes := {}
	for tick in 44:
		await physics_frame
		if tick==0: continue
		verify(game.cluster.arrow!=0,"blinking HUD")
		flashes[game.compact.indicators[0].emission_energy_multiplier] = true
	verify(flashes.size()==2,"vehicle lamp did not blink")
	game.pressed = ""
	key(KEY_W)
	verify(not "W" in game.pressed,"old accelerator")
	key(KEY_I)
	verify("W" in game.pressed,"new accelerator")
	drag()
	key(KEY_F9)
	var gps_release := InputEventMouseButton.new()
	gps_release.button_index = MOUSE_BUTTON_RIGHT
	root.push_input(gps_release,true)
	verify(game.gps.panel.visible,"GPS remap")
	key(KEY_ESCAPE)
	verify(not game.gps.panel.visible and not paused,"GPS escape")
	verify(not game.looking,"right mouse latched across GPS")
	drag()
	verify(game.looking and absf(game.orbit)>1.,"drag")
	key(KEY_P)
	verify(paused and not game.looking and game.orbit==0,"pause orbit")
	key(KEY_UP)
	verify(not paused and "W" in game.pressed,"arrow override")
	drag()
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	root.push_input(release,true)
	var old = game.orbit
	game.view(.1)
	verify(not game.looking and absf(game.orbit)<absf(old),"recenter")
	key(KEY_3)
	for i in 3: await process_frame
	drag()
	verify(game.overhead and not game.looking and game.orbit==0,"overhead drag")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	await process_frame
	game.menu.conditions_panel()
	panel = game.menu.planner
	panel.find_child("ResetKeys",true,false).pressed.emit()
	verify(panel.options.bindings==Bindings.DEFAULTS,"reset keys")
	panel.find_child("Cancel",true,false).pressed.emit()
	verify(game.menu.options.bindings.W==KEY_I,"cancel reset")
	game.menu.launch(-1)
	for i in 6: await physics_frame
	game.car.freeze = true
	game.car.linear_velocity = Vector3(13.,0.,-20.)
	game.car.speed_mps = 20.
	game.heading = Vector3.FORWARD
	game.car.basis = Basis.IDENTITY
	game.view(.5)
	verify(absf(game.heading.x)<.001,"reduced motion")
	game.travel.reduced = false
	game.view(.5)
	verify(game.heading.x>.1,"velocity blend")
	game.heading = Vector3.RIGHT
	game.view(.1)
	var high = game.heading.x
	game.travel.damping = 70
	game.heading = Vector3.RIGHT
	game.view(.1)
	verify(game.heading.x<high,"damping")
	game.show_menu()
	await process_frame
	game.menu.conditions_panel()
	panel = game.menu.planner
	panel.find_child("ResetKeys",true,false).pressed.emit()
	panel.find_child("large",true,false).button_pressed = false
	panel.find_child("Apply",true,false).pressed.emit()
	game.menu.launch(-1)
	verify("WASD" in game.hints.text and "Cruise" in game.hints.text,"default hints")
	var input_angles := []
	for response in [.7,1.3]:
		game.car.recover()
		game.car.response = response
		for i in 12: await physics_frame
		for i in 6:
			game.pressed = "A"
			await physics_frame
		input_angles.append(game.car.steer)
	verify(input_angles[1]>input_angles[0]*1.5,"steering response")
	print("steering angles ",input_angles)
	print("Input review failures ",failed)
	quit(int(failed))
