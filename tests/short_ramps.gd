extends SceneTree

# Each chain starts on an existing approach, spans the entire covered section
# in OSM order and ends on the existing departure. Coarse hints only select
# the initial Seattle band. All actual drive geometry comes from that band.
const Geo = preload("res://places/geo.gd")
const Router = preload("res://places/router.gd")
const RUNS = [
	[Vector2(1481,-6725),"4729715","4722412","439148783"],
	[Vector2(1360,-6618),"439148787","4722415","4722416"],
	[Vector2(11031,915),"1165641298","30617899","966771537","30617902"],
	[Vector2(1965,3488),"437530484","4810356","4725280"],
	[Vector2(7357,3712),"621898611","621898610","14382132"],
	[Vector2(7785,3956),"160643782","160634187","160634196"],
	[Vector2(979,-2294),"4637359","4637363","1067912206","1067912205","4848619"],
	[Vector2(12184,4801),"4744413","4744435","4744417"],
	[Vector2(12102,4690),"4744405","31884787","31884808"]
]

const UNDERGROUND = [
	[Vector2(8090,4140),"344287120","160640896","160640906"],
	[Vector2(334,1482),"96260967","106927268","171121251"],
	[Vector2(365,1401),"428227916","171121268","1383924412","623536802"],
	[Vector2(413,1091),"96260970","96260963","426055964","6453040"],
	[Vector2(349,1176),"608799189","608799188","1217909729","124940362","1217909732","1217909736","426055964","6453040"],
	[Vector2(2495,3685),"4810376","4810379","481403971","98733142"],
	[Vector2(7268,3544),"531647128","42856600","14382125","1493558953"],
	[Vector2(58,3300),"635713741","635718966","668520065","635718965","548597249","243738295"]
]

func _initialize(): run.call_deferred()

func run():
	var failures := 0
	var args := OS.get_cmdline_user_args()
	var runs := 0
	for item in UNDERGROUND if "--underground" in args else RUNS:
		if "--only" in args and item[2]!=args[-1]: continue
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		game.menu.picker.online.button_pressed = false
		game.menu.start_place(Geo.unproject(Geo.region(200).origin,item[0]))
		var reason:String = await drive(game,item.slice(1))
		if reason:
			failures += 1
			printerr("FAIL ",item[2]," ",reason)
		runs += 1
		game.free()
		paused = false
		await process_frame
	print("Short ramp tests ",runs," failures ",failures)
	quit(int(not runs or failures!=0))

func drive(game,ids:Array) -> String:
	if not game.running or game.live or paused: return "no installed start"
	var district = game.district
	var route := Curve2D.new()
	var ways := []
	var entry := 0.
	var exit := 0.
	var covered := 0.
	for id in ids:
		var road:Dictionary = district.roads.by_id.get(id,{})
		if not road and ids[1]=="635718966":
			# Read the far exit for steering only. The map must still
			# mount it during the drive through the long SR 99 tunnel.
			var stream = district.stream
			var far:Dictionary = stream.prepare("-1_0",stream.manifest.bands["-1_0"])
			if far:
				for other in far.pack.roads:
					if other.id==id: road=other
		if not road or not road.forward or road.backward: return "missing one-way "+id
		if ways and ways[-1].nodes[-1]!=road.nodes[0]: return "disconnected "+id
		if id=="1067912206":
			if road.get("covered") or road.get("bore"): return "unexpected roof between portals"
		elif id!=ids[0] and id!=ids[-1] and not road.get("covered"): return "not covered "+id
		var before := route.get_baked_length()
		if id==ids[-1]: exit = route.get_baked_length()
		for j in range(int(not ways.is_empty()),road.points.size()):
			var p:Array = road.points[j]
			route.add_point(Vector2(p[0],p[1]))
		if road.get("covered"): covered += route.get_baked_length()-before
		ways.append(road)
		if id==ids[0]: entry = route.get_baked_length()
	var start := entry-minf(20.,entry-.5)
	var stop := exit+14.
	if start<0. or stop>route.get_baked_length(): return "insufficient approach"
	var origin := route.sample_baked(start)
	var end := route.sample_baked(stop)
	var forward := Router.new().solve(origin,end,[ways])
	var reverse := Router.new().solve(end,origin,[ways])
	if absf(forward.get("length",0.)-(stop-start))>.3 or not reverse.has("error"):
		return "wrong travel permissions "+str(forward.get("error",""))
	var car = game.car
	var axis := origin.direction_to(route.sample_baked(start+2.))
	var h:float = district.roads.deck_height(origin,ids[0])
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),Vector3(origin.x,h+.55,origin.y)))
	for tick in 45: await physics_frame
	var peak := 0.
	var worst := 0.
	var previous := start
	var air := 0
	var dirt := 0
	var last:Vector3 = car.map_position
	var step := 0.
	for tick in ceili(1200.+(stop-start)*10.):
		await physics_frame
		var at:Vector3 = car.map_position
		var p := Vector2(at.x,at.z)
		var s := route.get_closest_offset(p)
		var lateral := p.distance_to(route.sample_baked(s))
		step = maxf(step,at.distance_to(last))
		# At the sharp Convention Place corner the nearest projection
		# switches segments as the car rounds the inside of the bend.
		var corner:bool = ids[1]=="608799188" and absf(s-entry-4.55)<3.
		if paused or car.reset_pending or not district.available(p) or step>1. or absf(s-previous)>(3. if corner else 1.) or lateral>1.45:
			return "interrupted at %s station %.2f lateral %.2f step %.2f"%[at,s-entry,lateral,step]
		last = at
		previous = s
		peak = maxf(peak,car.speed_mps)
		worst = maxf(worst,lateral)
		if car.surface=="air": air+=1
		elif car.surface!="asphalt": dirt+=1
		if s>=stop:
			print(ids[1]," travelled ",s-start," covered ",covered," peak ",peak," max lateral ",worst," max step ",step," dirt ",dirt," air ",air," requests ",district.stream.attempts)
			if dirt or air or district.stream.attempts: return "pavement or offline failure"
			return ""
		var tight:bool = ids[1]=="608799188" and s<entry+14.
		var heading := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var aim := route.sample_baked(s+(4.75 if tight else 6.))-p+heading*(.55 if tight else 1.33)
		var correction:float = -atan(5.32*heading.cross(aim)/maxf(1.,aim.length_squared()))-car.steer
		game.pressed = "W" if car.speed_mps<8. else "S" if car.speed_mps>8.65 else ""
		if tight: game.pressed = "W" if car.speed_mps<3.8 else "S" if car.speed_mps>4.4 else ""
		if correction>.003: game.pressed+="A"
		if correction<-.003: game.pressed+="D"
	return "stalled at %s station %.2f"%[last,previous-entry]
