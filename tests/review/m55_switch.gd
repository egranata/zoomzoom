extends SceneTree

const Geo=preload("res://places/geo.gd")
var game
var errors:=0
func _initialize(): run.call_deferred()

func key(code:Key):
	var press:=InputEventKey.new()
	press.pressed=true
	press.physical_keycode=code
	game._input(press)

func check(ok:bool,reason:String):
	if not ok:
		errors+=1
		printerr("FAIL ",reason)

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/m5-review"):
		quit(2)
		return
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.settings()
	var panel=game.menu.planner
	check(panel.users.pedestrians.button_pressed,"default")
	panel.users.pedestrians.button_pressed=false
	panel.launch()
	check(not Geo.prefs().options.pedestrians,"not persisted by launcher")
	game.menu.picker.online.button_pressed=false
	game.menu.start_place(Geo.places()[10])
	for j in 140: await physics_frame
	var walk=game.pedestrians
	var fleet=game.traffic
	check(walk.walkers.is_empty() and fleet.cars,"launcher choice ignored")
	key(KEY_ESCAPE)
	check(paused and game.walk_choice.is_visible_in_tree(),"missing pause switch")
	game.walk_choice.button_pressed=true
	check(walk.enabled and Geo.prefs().options.pedestrians,"not persisted by pause")
	key(KEY_UP)
	for j in 120: await physics_frame
	check(walk.walkers.size()>0,"no walkers after resume")
	key(KEY_ESCAPE)
	var positions:={}
	for w in walk.walkers: positions[w]=w.at
	for j in 30: await physics_frame
	for w in walk.walkers: check(positions.get(w)==w.at,"movement during pause")
	for index in [0,3,1,0]:
		game.traffic_choice.select(index)
		game.traffic_choice.item_selected.emit(index)
	check(walk.walkers.is_empty() and not fleet.cars and game.walk_choice.disabled,"rapid changes")
	check(Geo.prefs().options.pedestrians,"lost pedestrian preference")
	key(KEY_ESCAPE)
	for j in 4: await process_frame
	game.menu.settings()
	panel=game.menu.planner
	check(panel.users.pedestrians.disabled and panel.users.pedestrians.button_pressed,"menu reload")
	panel.users.choice.select(1)
	panel.users.choice.item_selected.emit(1)
	check(not panel.users.pedestrians.disabled,"menu did not reactivate")
	print("Pedestrian controls errors ",errors)
	quit(int(errors!=0))
