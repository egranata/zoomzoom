extends SceneTree

# Exercise deterministic driving decisions against the installed packs.
# No changes to map data or actor transforms during a measured maneuver.
const Geo = preload("res://places/geo.gd")
const MERGE := Vector2(-2651.846,-135.515)
var game
var t
var errors := 0

func _initialize(): run.call_deferred()

func check(ok:bool,message:String):
	if ok: return
	printerr("FAIL ",message)
	errors += 1

func isolate():
	t.clear()
	t.spawn_timer = 3000.
	t.tick(.1)

func approach(id:String,node:String) -> Dictionary:
	for e in t.graph.incoming.get(node,[]):
		if e.way==id: return e
	return {}

func run():
	var merge := "--merge" in OS.get_cmdline_user_args()
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed = false
	game.menu.options.traffic = 2
	game.menu.start_place(Geo.unproject(Geo.region(100).origin,MERGE+Vector2(-90,-100)) if merge else Geo.places()[18])
	for i in 8: await physics_frame
	t = game.traffic
	if not t or not t.cars:
		printerr("No installed traffic")
		quit(1)
		return
	if merge:
		merge_test()
	else:
		await impact()
		signal_test()
		stop_test()
	print("Traffic checks failures ",errors)
	quit(int(errors!=0))

func impact():
	# Deliberately rear-end the first seeded car, then back away from
	# the lane. No crash cutscene, no scoring and no duplicate actor.
	var c = t.cars[0]
	var axis:Vector3 = c.axis()
	var driver = game.car
	driver.transform = Transform3D(c.basis,c.at-axis*11.)
	driver.linear_velocity = axis*26.
	driver.cruise_active = true
	driver.cruise_speed = 26.
	var contact := false
	var recovered := false
	for i in 390:
		await physics_frame
		if not is_instance_valid(c): break
		if c.crash>0. and not contact:
			contact = true
			print("Contact frame ",i," speed ",driver.speed_mps)
			check(not driver.cruise_active and driver.speed_mps<24.,"cruise or impulse")
			check(c.direction==2 and c.braking and c.state=="contact","no visible hold")
			driver.transform = Transform3D(c.basis,c.at-axis*35.)
			driver.linear_velocity = Vector3.ZERO
		if contact and c.crash<=0. and c.speed>1.:
			recovered = true
			print("Recovered frame ",i)
			break
	check(contact and recovered and not paused and not driver.reset_pending,"physical handoff and recovery")

func signal_test():
	isolate()
	var hub:String = t.graph.hub
	var e := approach("812640086",hub)
	if not e:
		check(false,"Reserve missing")
		return
	var c = t.spawn(e,1,e.start+2.,false)
	if not c:
		check(false,"Reserve spawn")
		return
	var before := c.at as Vector3
	var stop:float = c.plans[0].bar
	for i in 180:
		game.district.roads.elapsed = i*.1
		t.tick(.1)
	check(c.speed<.1 and absf(c.s-stop)<.5 and before.distance_to(c.at)>10.,"bar on red")
	print("Signal gap ",stop-c.s)
	for i in 100:
		game.district.roads.elapsed = 25.+i*.1
		t.tick(.1)
		if not is_instance_valid(c) or c.edge.v!=hub: break
	check(is_instance_valid(c) and c.edge.v!=hub,"did not clear green")

func stop_test():
	isolate()
	var e := approach("812640086",t.graph.hub).duplicate()
	e.signal = false
	e.stop = true
	var c = t.spawn(e,1,e.start+2.,false)
	if not c:
		check(false,"Stop fixture unavailable")
		return
	var plan:Dictionary = c.plans[0]
	var stopped := 0
	for i in 190:
		t.tick(.1)
		if not is_instance_valid(c): break
		if c.speed<.2: stopped += 1
		if plan.admitted: break
	check(stopped>=9 and plan.admitted,"complete stop and restart")
	print("Stop ticks ",stopped)

func merge_test():
	isolate()
	var ramp := approach("14318160","137662005")
	var main := approach("704700830","137662005")
	if not ramp or not main:
		check(false,"Elko interchange unavailable")
		return
	var feeder = t.spawn(ramp,0,ramp.finish-50.,false)
	var through = t.spawn(main,1,main.finish-115.,false)
	if not feeder or not through:
		check(false,"Missing merge participants")
		return
	# A paused on-ramp driver finds a gap beside a moving I-80 car.
	feeder.desire = 1.
	through.desire = 1.
	feeder.speed = 0.
	through.speed = 30.
	var held := false
	var clearance := INF
	var entry := 0
	var passed := 0
	for i in 230:
		t.tick(.1)
		if not is_instance_valid(feeder) or not is_instance_valid(through): break
		held = held or feeder.state in ["yield","following"]
		clearance = minf(clearance,feeder.at.distance_to(through.at))
		check(not t.overlap(feeder.point(),feeder.forward,through.point(),through.forward),"chassis overlap")
		if not entry and feeder.edge.kind=="motorway": entry = i
		if not passed and through.edge.way!=main.way: passed = i
		if entry and passed: break
	print("Elko through ",passed," ramp ",entry," held ",held," min gap ",clearance)
	check(held and passed>0 and entry>passed and clearance>2.1,"Elko merge yield")
	isolate()
	var slow = t.spawn(main,1,main.finish-130.,false)
	var fast = t.spawn(main,1,main.finish-215.,false)
	if not slow or not fast:
		check(false,"Passing fixture unavailable")
		return
	slow.speed = 5.
	slow.desire = .19
	fast.speed = 25.
	fast.desire = .96
	var overtook := false
	for i in 100:
		t.tick(.1)
		if not is_instance_valid(fast) or not is_instance_valid(slow): break
		if fast.lane==0 and fast.passed and fast.s>slow.s and fast.s>fast.change_end:
			overtook = true
			break
	print("Overtook in open lane ",overtook)
	check(overtook,"did not pass slow leader")
