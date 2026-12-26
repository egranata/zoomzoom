extends SceneTree

var game
var failures := 0
var mode := OS.get_cmdline_user_args()[-1]

func _initialize():
	run.call_deferred()

func check(ok:bool,msg:String):
	if not ok:
		printerr("FAIL ",msg)
		failures += 1

func find(id:String):
	for b in game.menu.find_children(id,"Control",true,false):
		if b.is_visible_in_tree(): return b
	return null

func press(key:Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = key
		root.push_input(event,true)
	for i in 3: await process_frame

func click(id:String):
	var b=find(id)
	if b==null:
		check(false,"no "+id)
		return
	var box:Rect2=b.get_global_rect()
	check(root.get_visible_rect().encloses(box),"clipped "+id)
	var motion := InputEventMouseMotion.new()
	motion.position=box.get_center()
	root.push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=motion.position
		event.pressed=down
		root.push_input(event,true)
	for i in 3: await process_frame

func wait_job():
	var deadline:=Time.get_ticks_msec()+80000
	while (game.district.thread or paused and not game.district.failure) and Time.get_ticks_msec()<deadline:
		await process_frame
	for i in 5: await process_frame

func probe_controls():
	await click("Seattle")
	await click("World")
	check(not find("Online").button_pressed,"online must be opt-in")
	var label:Label=game.menu.planner.message
	check(label.get_visible_line_count()==label.get_line_count(),"instructions clipped")
	check(not label.get_global_rect().intersects(find("StartWorld").get_global_rect()),"instructions overlap start")
	for id in ["Imagery","Online"]:
		var before:bool=find(id).button_pressed
		await click(id)
		check(find(id).button_pressed!=before,"toggle "+id)
		await click(id)
		check(find(id).button_pressed==before,"restore "+id)
	for pair in [["Latitude",""],["Latitude","-91"],["Latitude","1e400"],["Longitude","180"],["Disk","0"],["Transfer","-1"],["Memory","127"]]:
		var field=find(pair[0])
		var prev:String=field.text
		field.text=pair[1]
		await click("StartWorld")
		check(not game.running,"invalid setting "+str(pair))
		field.text=prev
	var stale=find("StartWorld")
	find("Track").pressed.emit()
	stale.pressed.emit()
	check(not game.running and find("Circuit")!=null,"stale world control started game")
	await click("World")
	await press(KEY_ESCAPE)
	check(not game.running and find("Circuit")!=null,"world cancel")
	await click("World")
	await click("StartWorld")
	await wait_job()
	check(paused and game.district.attempts==0 and game.blocked_spawn,"unprepared offline start")
	var p:Vector3=game.car.position
	await press(KEY_UP)
	await wait_job()
	check(paused and game.car.position==p and game.district.attempts==0,"offline retry")
	await press(KEY_ESCAPE)
	check(game.menu!=null and not game.running,"blocked menu")
	await click("World")
	await click("Online")
	await click("StartWorld")
	check(paused,"loading did not hold car")
	await press(KEY_ESCAPE)
	check(game.menu!=null and not game.running,"cancel did not return")
	for i in 15: await process_frame
	check(not game.running,"late job launched car")

func live_drive():
	await click("World")
	if mode=="live":
		await click("Online")
	else:
		check(find("Online").disabled,"offline flag ignored")
	await click("StartWorld")
	await wait_job()
	var d=game.district
	if paused:
		check(false,"blocked "+d.failure)
		return
	for i in 90: await physics_frame
	check(game.car.surface=="asphalt","start surface "+game.car.surface)
	check(d.attempts==0 if mode=="replay" else d.attempts>0,"wrong source use")
	var start:Vector3=game.car.position
	var bodies=d.find_children("*","CollisionShape3D",true,false)
	var first=d.tiles[d.home].node
	var detail=first.get_node("detail")
	var furniture=first.get_node("furniture")
	d.auto_range=500.
	d.set_quality(0)
	d.next_quality=-1
	d.next_update=0
	var fps:=Engine.get_frames_per_second()
	d._process(0.)
	var expected:=570. if fps>=55 else (400. if fps>0 and fps<42 else 500.)
	print("Automatic FPS ",fps," visibility ",d.auto_range)
	check(d.auto_range==expected and detail.visibility_range_end==expected,"automatic quality")
	for i in 3:
		await press(KEY_F2)
		var distance:float=[210.,950.,d.auto_range][i]
		check(detail.visibility_range_end==distance and furniture.visibility_range_end==distance,"F2 draw distance")
		check(d.quality==(i+1)%3,"quality control")
		check(bodies==d.find_children("*","CollisionShape3D",true,false),"quality changed collision")
	var coord:String=game.street_map.road_label(Vector2(-3000,-3000),Vector2.UP)
	check("," in coord,"missing coordinate fallback")
	for i in 200:
		game.pressed = "W"
		await physics_frame
	var travel:=start.distance_to(game.car.position)
	print("Travel ",travel," m on ",game.car.surface," source ",d.attempts," / ",d.transferred)
	check(travel>10 and game.car.surface=="asphalt" and not paused,"drive")
	await press(KEY_ESCAPE)
	check(paused,"manual pause")
	await press(KEY_UP)
	check(not paused,"manual resume")
	if mode=="replay":
		# Use a mapped road aimed at the missing eastern tile, settle all
		# wheels, then inject an incoming velocity. Physics owns the stop.
		var road = d.tiles[d.home].roads.filter(func(r): return r.name=="East Garrison Road" and absf(float(r.points[1][0])-d.span)<.1)
		check(not road.is_empty(),"Boise road fixture changed")
		if road.is_empty(): return
		var row:Array=road[0].points
		var a:=Vector2(row[0][0],row[0][1])
		var b:=Vector2(row[1][0],row[1][1])
		var dir:=a.direction_to(b)
		var p:=b-dir*25.
		game.car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(p.x,d.elevation(p.x,p.y)+.7,p.y)))
		for i in 60: await physics_frame
		check(not paused and game.car.surface=="asphalt","guard approach")
		game.car.linear_velocity=Vector3(dir.x,0,dir.y)*37.
		for i in 90:
			await physics_frame
			if paused: break
		var room:float=d.span-game.car.position.x
		print("Guard margin ",room," m at ",game.car.speed_mps," m/s on ",game.car.surface)
		check(room>=4 and room<=8 and game.car.surface=="asphalt","unverified stop")
		check(paused and game.blocked_at.is_finite(),"unprepared edge kept moving")
		var held:Vector3=game.car.position
		await press(KEY_UP)
		for i in 5: await process_frame
		check(paused and held==game.car.position and d.attempts==0,"failed retry moved car")
		await press(KEY_ESCAPE)
		check(game.menu!=null and not game.live,"lost menu at boundary")

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	if mode=="controls":
		await probe_controls()
	else:
		await live_drive()
	print("World menu failures ",failures)
	quit(int(failures>0))
