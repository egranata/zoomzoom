extends SceneTree

const Geo = preload("res://places/geo.gd")
const State = preload("res://places/drive_state.gd")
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

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var initial = Geo.prefs()
	for cycle in 2:
		var seen := {}
		for i in 3:
			game.menu.garage_button.pressed.emit()
			var garage = game.menu.planner
			garage.get_node("abs_enabled").button_pressed = false
			garage.get_node("Blind").pressed.emit()
			var slot = game.car.model
			seen[slot] = true
			verify(game.compact.model==0 and game.district==null and not game.car.damage_enabled and game.car.unlimited,"blind setup")
			for frame in 52:
				game.pressed = "W"
				await physics_frame
			print("Trial ",slot," speed ",game.car.speed_mps)
			verify(game.car.speed_mps>1 and not game.car.abs_enabled,"trial drive")
			var reveal = game.traffic_panel.find_child("Reveal",true,false)
			verify(not reveal.is_visible_in_tree(),"premature reveal")
			key(KEY_ESCAPE)
			for node in game.find_children("*","Control",true,false):
				if node.is_visible_in_tree() and (node is Label or node is Button):
					verify(game.car.spec.title not in node.text,"leaked identity")
			verify(reveal.is_visible_in_tree(),"missing reveal")
			reveal.pressed.emit()
			verify(game.car.spec.title in reveal.text and reveal.disabled,"reveal mismatch")
			key(KEY_ESCAPE)
			await process_frame
			verify(Geo.prefs()==initial and not game.menu.options.get("blind",false),"trial preferences leaked")
		verify(seen.size()==3,"incomplete trial order")
	game.menu.options.merge({"traffic":0,"model":2,"tank":0,"damage":true,"unlimited":false,"abs_enabled":false},true)
	game.menu.start_place(Geo.places()[18])
	for i in 90: await physics_frame
	game.car.wear(1.)
	game.street_map.trip_metres = 4756.25
	game.overhead = true
	game.street_map.visible = true
	game.traffic.seed_value = 321
	key(KEY_F1)
	key(KEY_ESCAPE)
	var checkpoint = game.traffic_panel.find_child("Checkpoint",true,false)
	var seat = game.car.map_position
	checkpoint.pressed.emit()
	print("checkpoint ",checkpoint.text)
	if not checkpoint.disabled:
		quit(1)
		return
	key(KEY_ESCAPE)
	game.menu.show_trips()
	var panel = game.menu.planner
	var store = panel.store
	panel.select(0)
	var id = panel.selected
	var data = store.reopen(id)
	verify(data.free_drive and State.valid(data.drive),"free state")
	for pair in [["wear",NAN],["fuel",68.2],["distance",-1.],["economy",INF],["environment",false],["seed","wrong"],["overhead",1]]:
		var bad = data.drive.duplicate(true)
		bad[pair[0]] = pair[1]
		verify(not State.valid(bad),"invalid "+pair[0])
	for pair in [["traffic",-1],["model",13],["model",{}],["traffic","0"],["damage",false],["pedestrians","false"]]:
		var bad = data.drive.duplicate(true)
		bad.options[pair[0]] = pair[1]
		verify(not State.valid(bad),"invalid option "+pair[0])
	for invalid in ["fuel","cursor","free_drive","basis"]:
		var bad = data.duplicate(true)
		if invalid=="fuel": bad.drive.fuel = -1.
		elif invalid=="cursor": bad.cursor = 1
		elif invalid=="free_drive": bad.free_drive = "false"
		else: bad.start.basis = Basis(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO)
		verify(store._publish(bad).ok,"publish fixture")
		for candidate in store.state().saved:
			if candidate==id: continue
			verify(store.reopen(candidate).has("error") and store.route_preview(candidate).has("error"),"accepted malformed "+invalid)
	var wall := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.4,.4,.4)
	hit.shape = box
	wall.add_child(hit)
	wall.position = seat
	root.add_child(wall)
	for i in 2: await physics_frame
	panel.start()
	for i in 15: await physics_frame
	verify(not game.running and game.menu!=null,"obstructed resume")
	if game.running: game.show_menu()
	wall.free()
	for i in 3: await physics_frame
	game.menu.show_trips()
	panel = game.menu.planner
	panel.select(panel.ids.find(id))
	panel.start()
	for i in 60: await physics_frame
	verify(game.running and game.car.map_position.distance_to(seat)<.45 and game.car.linear_velocity.length()<.3,"stationary resume")
	verify(game.car.model==2 and game.car.damage==1 and not game.car.abs_enabled and game.car.fuel_l==0 and not game.car.has_power,"disabled empty coupe")
	verify(not game.gps.route and game.traffic.seed_value==321 and game.overhead and not game.show_hints and game.street_map.visible and absf(game.street_map.trip_metres-4756.25)<.2,"meter and view")
	game.pressed = "H"
	for i in 5: await physics_frame
	verify(game.car.damage==0 and not game.car.has_power,"repair refilled")
	key(KEY_ESCAPE)
	game.gas_choice.button_pressed = true
	key(KEY_UP)
	for i in 30:
		game.pressed = "W"
		await physics_frame
	verify(game.car.speed_mps>1 and game.car.fuel_l==0,"unlimited resume")
	print("Persistence review failures ",failed)
	quit(int(failed))
