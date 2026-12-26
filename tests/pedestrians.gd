extends SceneTree
const Geo = preload("res://places/geo.gd")
const Auto = preload("res://traffic/vehicle.gd")
var errors := 0
var game
var people
var fleet
var crossing_frames := 0
var entries := 0

func _initialize(): run.call_deferred()

func check(condition:bool,message:String):
	if condition: return
	if errors<8: printerr("FAIL ",message)
	errors += 1

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/pedestrian-test"):
		printerr("Use a disposable XDG_DATA_HOME marked pedestrian-test")
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var city := 15
	if "--elko" in args: city = 10
	if "--seattle" in args: city = 0
	if "--glasgow" in args: city = -1
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.photo = true
	game.menu.options.traffic = 2
	game.menu.options.pedestrians = true
	game.menu.picker.online.button_pressed = false
	game.menu.start_place(Geo.places()[city] if city>=0 else Geo.coordinates("48.1944337","-106.6301787"))
	while paused and city<0 and not game.generator().failure: await process_frame
	if paused:
		printerr("Unable to load district")
		quit(1)
		return
	for i in 90: await physics_frame
	people = game.pedestrians
	fleet = game.traffic
	var count:int = people.walkers.size()
	var marked:Array = people.walkers.filter(func(w): return w.marked)
	print("Location ",city," walkers ",count," crossings ",marked.size()," vehicles ",fleet.cars.size())
	check(count>0 and count<=12,"missing sidewalk population")
	check(people.find_children("*","CollisionObject3D",true,false).is_empty(),"physical pedestrian collision")
	if city>=0: check(not marked.is_empty(),"missing painted crossing")
	fleet.clear()
	if city<0: generated_crossing()
	elif marked: cycle(marked)
	if count>0: contact(people.walkers.front())
	game.set_pedestrians(false)
	check(people.walkers.is_empty() and people.get_child_count()==0,"stale meshes or signals")
	game.set_pedestrians(true)
	people.tick(.02)
	check(not people.walkers.is_empty(),"no walkers after reenable")
	game.set_traffic(0)
	people.tick(.02)
	check(people.get_child_count()==0,"walkers with traffic disabled")
	print("Entries ",entries," crossing frames ",crossing_frames," failures ",errors)
	quit(int(errors>0))

func cycle(marked:Array):
	var probe = marked[0]
	var lights = game.district.roads
	var dt := 1./30.
	var previous:Vector3 = probe.at
	var tested := false
	for t in 2250:
		lights.elapsed = t*dt
		var active:bool = probe.phase=="crossing"
		people.tick(dt)
		check(previous.distance_to(probe.at)<.09,"discontinuous foot path")
		previous = probe.at
		for w in marked:
			if w.signalized:
				check(w.icons.size()==2 and w.icons[0].mesh==people.lenses[people.walk_open(w)],"inconsistent curb signals")
				if w.phase=="crossing":
					check(lights.signal_state(lights.elapsed,w.group)=="red","pedestrian against a moving lane")
		if probe.phase=="crossing":
			crossing_frames += 1
			if not active:
				entries += 1
				check(people.walk_open(probe),"entry outside walk interval")
			if not tested:
				vehicle_yield(probe)
				tested = true
	check(entries>0 and crossing_frames>100,"no completed light cycle")

func vehicle_yield(w):
	var car := Auto.new()
	car.setup(100)
	var axis:Vector2 = w.cross.orthogonal()
	car.forward = -axis
	car.at = people.ground(w,w.center+axis*4.3)+Vector3.UP*.55
	car.target = 12.
	fleet.follow(car)
	check(car.state=="crosswalk" and car.target==0,"traffic ignored walk")
	check(people.yield_distance(car.at+Vector3.UP*6,car.forward,20.)==INF,"traffic on another level stopped")
	check(people.yield_distance(car.at,car.forward,2.)==INF,"outside lookahead")
	car.speed = 7.
	fleet.cars.append(car)
	check(not people.safe_entry(w),"walk into approaching car")
	fleet.cars.erase(car)
	car.free()

# The Glasgow fixture has no confirmed zebra. Feed the live mesh builder
# four synthetic stripe stations and overlay that observation on a real
# generated street in memory. Restore each road before trying the next.
func generated_crossing():
	var gen = game.generator()
	var mesh = preload("res://live/mesh.gd").new()
	mesh.span = 100.
	mesh.extent = Vector2.ONE*mesh.span
	mesh.heights.resize(65*65)
	mesh.heights.fill(0.)
	mesh.limit = 10000
	mesh.counts = {"asphalt":0,"paint":0,"furniture":0}
	var marks := {"crossing":[18.5,19.5,20.5,21.5]}
	mesh.road([[.3,.5],[.7,.5],7.,"minor","Fixture",marks,0],Vector2.ZERO)
	check(mesh.roads[0].get("crossing")==marks.crossing,"lost aerial stripe stations")
	if not mesh.roads[0].has("crossing"): return
	for r in gen.tiles[gen.home].roads:
		if r.has("crossing") or not people.eligible(r): continue
		var a := Vector2(r.points[0][0],r.points[0][1])
		var b := Vector2(r.points[1][0],r.points[1][1])
		if a.distance_to(b)<40. or a.distance_to(people.anchor)>150.: continue
		r.crossing = mesh.roads[0].crossing
		var candidates := []
		people.live_walks(candidates)
		r.erase("crossing")
		for w in candidates:
			if not w.marked or not people.clear_walk(w): continue
			w.p = w.curb()
			w.at = people.ground(w,w.p)
			if not people.safe_entry(w): continue
			w.model = people.Model.new()
			people.add_child(w.model)
			w.model.dress(people.wardrobe,2)
			w.phase = "waiting"
			people.walkers.append(w)
			people.advance(w,.02)
			check(w.phase=="crossing" and not w.signalized,"missing unsignalized walk")
			vehicle_yield(w)
			var before:Vector2 = w.p
			for t in 400:
				people.advance(w,.05)
				if w.phase=="walking": break
			check(w.phase=="walking" and w.p.distance_to(before)>2*w.half,"incomplete generated crossing")
			print("Synthetic crossing on ",r.name," travelled ",w.p.distance_to(before))
			people.remove(w)
			return
	check(false,"no clear street for synthetic generated crossing")

func contact(w):
	var car = game.car
	var before:Vector3 = car.position
	var velocity:Vector3 = car.linear_velocity
	car.position = w.at-car.map_origin+Vector3.UP*.55
	car.linear_velocity = Vector3.ZERO
	people.tick(1./60.)
	check(w.phase=="evading","walker failed to react")
	check(not w.model.visible or not people.endangered(w),"walker left inside car")
	check(car.linear_velocity==Vector3.ZERO and not car.reset_pending,"pedestrian changed player physics")
	car.position = before
	car.linear_velocity = velocity
	for i in 150: people.tick(1./60.)
	check(w.model.visible and w.phase!="evading","walker failed to recover")
