extends SceneTree

const Geo=preload("res://places/geo.gd")
const Estimate=preload("res://traffic/eta.gd")
var game
var errors:=0

func check(ok:bool,why:String):
	if ok: return
	errors+=1
	printerr("FAIL ",why)

func _initialize(): run.call_deferred()

func key(code:Key):
	var press:=InputEventKey.new()
	press.pressed=true
	press.physical_keycode=code
	game._input(press)

func select(index:int):
	game.traffic_choice.select(index)
	game.traffic_choice.item_selected.emit(index)

func eta():
	var path:={"points":PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(500,0)]),"speeds":PackedFloat32Array([10.,20.])}
	var traffic:={"density":0.,"cars":[]}
	var off:=Estimate.estimate(path,0,Vector2.ZERO,traffic)
	check(absf(off-30.)<.01,"cruising estimate")
	traffic.density=1.
	var base:=Estimate.estimate(path,0,Vector2.ZERO,traffic)
	check(base>off,"density did not affect free flow")
	for p in [Vector2(70,10),Vector2(350,0),Vector2(-30,0),Vector2(40,1)]:
		traffic.cars.append({"at":Vector3(p.x,0,p.y),"forward":Vector2.LEFT if p.x==40 else Vector2.RIGHT,"speed":0.})
	check(Estimate.estimate(path,0,Vector2.ZERO,traffic)==base,"unrelated cars change ETA")
	traffic.cars.append({"at":Vector3(100.,0.,0.),"forward":Vector2.RIGHT,"speed":0.})
	var queued:=Estimate.estimate(path,0,Vector2.ZERO,traffic)
	traffic.cars[-1].at.x=99.
	check(queued>base and is_equal_approx(queued,Estimate.estimate(path,0,Vector2.ZERO,traffic)),"queue ignored or duplicated at seam")
	check(Estimate.estimate(path,1,Vector2(250,0),traffic)<base,"passed queue retained")
	path.erase("speeds")
	check(is_finite(Estimate.estimate(path,0,Vector2.ZERO,traffic)),"legacy trip")

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/m5-review"):
		quit(2)
		return
	eta()
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	var menu=game.menu
	check(menu.options.traffic==2,"new profile default")
	menu.settings()
	menu.planner.users.choice.select(3)
	menu.planner.leave()
	check(menu.options.traffic==2,"canceled control persisted")
	menu.settings()
	menu.planner.users.choice.select(0)
	menu.planner.launch()
	check(menu.options.traffic==0 and Geo.prefs().options.traffic==0,"launcher apply")
	menu.picker.online.button_pressed=false
	menu.start_place(Geo.places()[18])
	for i in 30: await physics_frame
	var t=game.traffic
	check(t.cars.is_empty() and t.density==0,"off departure")
	var lamps=game.district.roads
	lamps.elapsed=19.9
	for i in 240: await physics_frame
	check(lamps.current[true]=="red" and lamps.current[false]=="red","signals off with traffic")
	key(KEY_G)
	var gps=game.gps
	check(gps.panel.visible and paused and not game.traffic_panel.visible,"control overlap in GPS")
	gps.picker.fill(Geo.places()[15])
	gps.picker.submit()
	while gps.worker: await process_frame
	if not gps.pending:
		printerr("GPS ",gps.note.text)
		quit(1)
		return
	check("ETA" in gps.note.text,"no preview ETA")
	gps.begin.pressed.emit()
	for i in 10: await physics_frame
	var off:float=gps.eta_seconds
	check(off>0 and "ETA" in gps.guidance._detail.text,"no live ETA")
	key(KEY_ESCAPE)
	check(paused and game.traffic_panel.visible,"pause control missing")
	key(KEY_G)
	check(paused and not gps.panel.visible,"GPS opened through pause")
	for index in [3,0,1,3,2,3]: select(index)
	check(t.density==1.5 and Geo.prefs().options.traffic==3,"rapid changes")
	key(KEY_UP)
	for i in 240: await physics_frame
	var busy:float=gps.eta_seconds
	check(busy>off,"guidance didn't refresh")
	check(not t.cars.is_empty(),"busy empty")
	print("Traffic off ETA ",off," busy ",busy," cars ",t.cars.size())
	key(KEY_ESCAPE)
	var paused_time:float=lamps.elapsed
	var poses:={}
	for c in t.cars: poses[c.id]=c.at
	for i in 30: await physics_frame
	check(lamps.elapsed==paused_time and poses.size()==t.cars.size(),"pause advanced world")
	for c in t.cars: check(poses.get(c.id)==c.at,"pause moved traffic")
	select(0)
	for i in 3: await physics_frame
	check(t.cars.is_empty(),"cars linger after Off")
	key(KEY_UP)
	for i in 90: await physics_frame
	check(t.cars.is_empty() and gps.eta_seconds<busy,"traffic resumed despite Off")
	key(KEY_G)
	gps.cancel.pressed.emit()
	check(not gps.route and gps.eta_seconds==0 and not gps.guidance.visible,"stale ETA")
	key(KEY_ESCAPE)
	select(1)
	key(KEY_ESCAPE)
	for i in 4: await process_frame
	check(game.menu and not is_instance_valid(t) and game.menu.options.traffic==1,"menu teardown")
	print("Control failures ",errors)
	quit(int(errors>0))
