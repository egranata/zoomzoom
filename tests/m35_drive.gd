extends SceneTree

func _initialize():
	run.call_deferred()

func times(values: PackedInt64Array):
	values.sort()
	var result := []
	for f in [.5,.95,.99]:
		if values: result.append(values[ceili(values.size()*f)-1])
	return result

var frame_us := PackedInt64Array()
var last_frame := 0
var video_bytes := 0

func record_frame():
	var now := Time.get_ticks_usec()
	if last_frame: frame_us.append(now-last_frame)
	last_frame = now
	video_bytes = maxi(video_bytes,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))

func run():
	var args := OS.get_cmdline_user_args()
	var route: Array = JSON.parse_string(FileAccess.get_file_as_string(args[-1]))
	if "--measure-render" in args:
		while Time.get_ticks_msec()<5500: await process_frame
	var road := Curve2D.new()
	for p in route: road.add_point(Vector2(p[0],p[1]))
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	if game.menu:
		var start_button := "Mercer" if "--mercer" in args else "Union"
		if "--landmark" in args: start_button = args[args.find("--landmark")+1]
		var slot := ["Union","Lake","Fourth","Floating","Mercer","Needle","Wheel"].find(start_button)
		assert(slot>=0)
		game.menu.picker.fill(game.menu.items[slot])
		game.menu.picker.submit()
		for i in 5: await process_frame
	var d = game.district
	var m7 := "--conditions" in OS.get_cmdline_user_args()
	if m7: load(ProjectSettings.globalize_path("res://").path_join("../tests/conditions7.gd")).configure(game.conditions)
	var car = game.car
	if not d.seattle or "--return-ramp" in args:
		var start := road.sample_baked_with_rotation(0)
		var p := start.origin
		d.focus(p,true)
		var height: float = d.roads.deck_height(p,args[args.find("--return-ramp")+1]) if "--return-ramp" in args else d.elevation(p.x,p.y)
		car.start_transform = Transform3D(Basis(Vector3.UP,atan2(-start.x.x,-start.x.y)),Vector3(p.x,height+.55,p.y))
		car.recover()
	for i in 25: await physics_frame
	var contact := func(object): print("Contact ",object.get_path()," ",object.get_meta("surface","other")," ",car.position," ",car.speed_mps)
	car.contact_monitor=true
	car.max_contacts_reported=4
	car.body_entered.connect(contact)
	var prev: Vector3 = car.position
	var worst := 0.
	var rough := 0
	var step := 0.
	var samples := []
	var begin := Time.get_ticks_msec()
	var distance := 0.
	var peak := 0
	var tiles := 0
	var previous_s := -100.
	if "--measure-render" in args: process_frame.connect(record_frame)
	for tick in 100000:
		await physics_frame
		var p := Vector2(car.position.x,car.position.z)
		var s := road.get_closest_offset(p)
		# In plan the Wye loop crosses the bridge we are still driving on.
		if absf(s-distance)>5:
			s = distance
			for j in range(-10,11):
				var candidate := clampf(distance+j*.1,0,road.get_baked_length())
				if p.distance_squared_to(road.sample_baked(candidate))<p.distance_squared_to(road.sample_baked(s)): s=candidate
		if tick%600==0:
			if s-previous_s<2: print("stuck ",p," ",s," ",car.surface); quit(1); return
			previous_s = s
		var error := p.distance_to(road.sample_baked(s))
		step = maxf(step,prev.distance_to(car.position))
		prev = car.position
		worst = maxf(worst,error)
		if car.surface!="asphalt":
			if rough%50==0: print("rough ",car.surface," ",p)
			rough+=1
		if tick%15==0:
			samples.append([p.x,p.y])
			peak = maxi(peak,OS.get_static_memory_usage())
			tiles = maxi(tiles,d.resident.size())
		if paused or car.reset_pending or step>1 or error>5 or absf(s-distance)>5 or not d.available(p) or not game.street_map.inside(p):
			print("Interrupted ",tick," ",p," offset ",s," previous ",distance," lateral ",error," surface ",car.surface," paused ",paused)
			quit(1)
			return
		distance = s
		if s>road.get_baked_length()-5:
			var stream = d.stream
			stream.close()
			print("RESULT ",JSON.stringify({"distance":s,"rough":rough,"step":step,"error":worst,"attempts":stream.attempts,
				"stats":stream.stats,"build_us":times(d.tile_usec),"mount_us":times(stream.activation_usec),
				"frame_us":times(frame_us),"video_bytes":video_bytes,"frames":frame_us.size(),"worst_frame_us":frame_us[-1] if frame_us else 0,
				"generated":d.tile_usec.size(),"tiles":tiles,"memory":peak,"seconds":(Time.get_ticks_msec()-begin)*.001,"samples":samples}))
			quit(int(rough>0 or stream.stats.failed>0))
			return
		var speed := 9. if d.seattle else 24.
		if p.x < -4300 and s>4100: speed = 18.
		if p.x < -6940: speed = minf(speed,11.)
		var axis := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		for j in range(-12,61,4):
			var a := road.sample_baked_with_rotation(maxf(0,s+j)).x
			var b := road.sample_baked_with_rotation(maxf(0,s+j+8)).x
			if a.dot(b)<.97: speed=minf(speed,sqrt(8.+maxi(j,0)*5.))
		var aim := road.sample_baked(s+clampf(car.speed_mps*.82,5.,18.))-p+axis*1.33
		var steer: float = -atan(5.32*axis.cross(aim)/maxf(1,aim.length_squared()))-car.steer
		game.pressed = ("W" if car.speed_mps<speed else "S" if car.speed_mps>speed+.45 else "")+("A" if steer>.001 else "D" if steer<-.001 else "")
	quit(1)
