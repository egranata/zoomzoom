extends SceneTree

const Geo=preload("res://places/geo.gd")
var errors:={}
var game
var counts:={}
var last:={}
var elapsed:=0.
var lamps
var walk

func count(key): counts[key]=counts.get(key,0)+1
func check(ok:bool,key:String,info=""):
	if ok: return
	errors[key]=errors.get(key,0)+1
	if errors[key]<=2: printerr("FAIL ",key," @",elapsed," ",info)

func _initialize(): run.call_deferred()

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/m5-review"):
		quit(2)
		return
	seed(13595)
	var which:=int(OS.get_cmdline_user_args()[-1])
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=2
	game.menu.options.pedestrians=true
	game.menu.start_place(Geo.places()[which])
	for i in 90: await physics_frame
	walk=game.pedestrians
	lamps=game.district.roads
	var t=game.traffic
	var signals:=0
	for w in walk.walkers:
		check(w.model.find_children("*","CollisionObject3D",true,false).is_empty(),"physical body")
		if w.signalized:
			signals+=1
			check(w.icons.size()==2,"missing curb signals",w.way)
	print("Start ",which," walkers ",walk.walkers.size()," signals ",signals)
	if not signals or not walk.walkers:
		printerr("Missing signalized crossing")
		quit(1)
		return
	# Accelerate only planner and animation ticks, keeping the same real
	# installed geometry and signal clock. Switch to physics again for UI.
	for i in 1650:
		elapsed=lamps.elapsed
		walk.tick(.1)
		t.tick(.1)
		observe(t)
		lamps.elapsed+=.1
	check(counts.get("complete",0)>0,"never completed a crossing")
	check(counts.get("walking",0)>0,"never walked on sidewalk")
	var w=walk.walkers[0]
	var original:Vector3=game.car.position
	game.car.freeze=true
	# Player arrives on top of the person from an arbitrary direction.
	game.car.position=w.at+Vector3.UP*.55-game.car.map_origin
	walk.tick(.016)
	check(w.phase=="evading","failed to evade")
	check(not w.model.visible or w.at.distance_to(game.car.map_position)>1.4,"stood inside player")
	game.car.position=original
	for j in 100: walk.tick(.1)
	check(w.model.visible and w.phase!="evading","lost pedestrian after near miss")
	surround(w,t)
	var body:Node=w.model
	var n:int=t.cars.size()
	game.set_pedestrians(false)
	check(not walk.walkers and not is_instance_valid(body),"stale pedestrian after switch")
	check(t.cars.size()==n and t.density==1.,"pedestrian switch altered cars")
	game.set_pedestrians(true)
	for j in 30: await physics_frame
	check(not walk.walkers.is_empty(),"no reactivation")
	game.set_traffic(0)
	check(not walk.walkers and game.walk_choice.disabled,"traffic off left activity")
	game.set_traffic(2)
	for j in 30: await physics_frame
	check(walk.walkers and not game.walk_choice.disabled,"restore traffic")
	game.show_menu()
	for j in 3: await process_frame
	check(not is_instance_valid(walk),"stale population in menu")
	print("Walk totals ",counts," failures ",errors)
	quit(int(not errors.is_empty()))

func observe(t):
	for w in walk.walkers:
		check(w.at.is_finite(),"position")
		if not w.model.visible: continue
		check(w.model.global_position.distance_to(w.at-game.car.map_origin)<.05,"misplaced model",w.way)
		var p:=Vector2(w.at.x,w.at.z)
		var offset:float=absf((p-w.center).dot(w.cross))
		count(w.phase)
		if w.phase in ["walking","waiting"]:
			check(offset>w.half,"sidewalk inside own road",w.way)
		if w.phase=="crossing":
			check(w.marked,"crossing without paint",w.way)
			var parallel:Vector2=w.cross
			var group:bool=absf(parallel.y)>absf(parallel.x)
			check(lamps.signal_state(elapsed,group)=="red","conflicting light",[w.way,w.group,elapsed])
			if last.get(w)!="crossing":
				count("entered")
				check(lamps.signal_state(elapsed,not group)=="green","started on yellow",w.way)
			var f:=parallel.orthogonal()
			var a:Vector2=w.center-f*10.
			var at:=Vector3(a.x,w.at.y+.55,a.y)
			check(walk.yield_distance(at,f,14.)<=10.1,"no yielding",w.way)
			check(walk.yield_distance(at+Vector3.UP*20.,f,14.)==INF,"wrong level",w.way)
		elif last.get(w)=="crossing" and w.phase=="walking": count("complete")
		last[w]=w.phase
		for c in t.cars:
			if c.at.distance_squared_to(w.at)>9.: continue
			var rel:=p-Vector2(c.at.x,c.at.z)
			check(absf(rel.dot(c.forward))>2.2 or absf(rel.cross(c.forward))>1.1 or absf(w.at.y-c.at.y)>2.,"person inside vehicle",[w.way,c.id,w.phase,c.state])
	for c in t.cars:
		if c.state=="crosswalk": count("AI yield")


# Force every escape along both curbs to be occupied. Dummy vehicles
# exist only in the planner for this single tick, never in the scene.
func surround(w,t):
	var parked:=[]
	for side in [-1.,1.]:
		for j in ceili(w.length)+1:
			var c=preload("res://traffic/vehicle.gd").new()
			c.setup(20000+parked.size())
			var p:Vector2=w.center+w.cross*side*(w.half+.81)+w.cross.orthogonal()*j
			c.at=Vector3(p.x,w.at.y,p.y)
			c.forward=w.cross.orthogonal()
			parked.append(c)
			t.cars.append(c)
	w.p=w.curb()
	w.phase="waiting"
	w.hold=1.
	walk.tick(.016)
	check(not w.model.visible and w.phase=="evading","visible inside blocked curb")
	for c in parked:
		t.cars.erase(c)
		c.free()
	for i in 130: walk.tick(.05)
	check(w.model.visible and w.phase!="evading","lost after blocked curb")
