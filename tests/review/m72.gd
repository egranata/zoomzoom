extends SceneTree
const Geo = preload("res://places/geo.gd")
var game
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func hold(keys:String,count:int):
	for i in count:
		game.pressed = keys
		await physics_frame

func check_lamps(mode:int,on:bool):
	var rig = game.lighting
	verify(rig.mode==mode and rig.enabled==on and game.compact.lit==on,"mode "+str(mode))
	verify((game.compact.fronts.emission_energy_multiplier>0.)==on,"front emission")
	verify(rig.beams.size()==2,"headlight pair")
	for beam in rig.beams:
		verify(beam.is_visible_in_tree()==on and beam.get_parent()==game.car,"beam "+str(on))
		verify(beam.basis.z.z>.9 and beam.basis.z.y>0,"beam aim")
	verify(game.conditions.clock.text.count(["Auto","On","Off"][mode])==1,"mode indicator")

func check_poles():
	var pool = game.lighting.pools
	var count := 0
	var heads = game.district.roads.lamp_heads.values()
	for lamp in pool:
		if not lamp.is_visible_in_tree(): continue
		count += 1
		var closest := INF
		for head in heads: closest = minf(closest,head.distance_to(lamp.global_position+game.car.map_origin))
		verify(closest<.01,"lamp chart position")
	print("Lit ",count," poles from ",heads.size()," heads")
	verify(count>0 and count<=12,"pool size")

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.merge({"traffic":0,"hour":0,"rate":0},true)
	game.menu.start_place(Geo.places()[18])
	await hold("",35)
	check_lamps(0,true)
	check_poles()
	var shift := Vector3(8192,0,0)
	game.car.position -= shift
	game.car.map_origin += shift
	game.district.position -= shift
	game.conditions.update()
	game.lighting.update(game,.016)
	check_poles()
	game.car.position += shift
	game.car.map_origin -= shift
	game.district.position += shift
	game.conditions.set_hour(12.)
	await hold("",4)
	check_lamps(0,false)
	verify(not game.lighting.visible,"day pool")
	await hold("L",20)
	check_lamps(1,true)
	await hold("",2)
	game.conditions.set_hour(0.)
	await hold("L",5)
	check_lamps(2,false)
	check_poles()
	var dim = game.compact.lamps.emission_energy_multiplier
	await hold("X",5)
	verify(game.compact.lamps.emission_energy_multiplier>dim,"brake while off")
	verify(Geo.prefs().options.lights==2,"persistence")
	paused = true
	game.update_hints()
	var save = game.traffic_panel.find_child("Checkpoint",true,false)
	save.pressed.emit()
	verify(save.disabled,"night checkpoint")
	var rig = game.lighting
	game.show_menu()
	await process_frame
	await process_frame
	verify(not is_instance_valid(rig),"rig leak")
	game.menu.launch(-1)
	await hold("",5)
	check_lamps(2,false)
	verify(game.lighting.pools.is_empty(),"track lamps")
	await hold("L",4)
	check_lamps(0,false)
	game.show_menu()
	await process_frame
	game.menu.show_trips()
	var panel = game.menu.planner
	panel.select(0)
	panel.start()
	await hold("",6)
	check_lamps(2,false)
	check_poles()
	print("Lamp review failures ",failed)
	quit(int(failed))
