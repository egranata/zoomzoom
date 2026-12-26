extends SceneTree

const Geo = preload("res://places/geo.gd")
var args := OS.get_cmdline_user_args()
var game
var gen
var gps

func fail(s):
	printerr("FAIL ",s)
	quit(1)

func _initialize(): run.call_deferred()

func run():
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	if "--picture" in args:
		while Time.get_ticks_msec()<5500: await process_frame
	game.menu.picker.online.button_pressed = not Geo.offline()
	game.menu.start_place(Geo.places()[10])
	gen = game.generator()
	gps = game.gps
	for i in 5: await physics_frame
	gps.open()
	gps.picker.address.text = "Jackpot, NV"
	gps.picker.submit()
	print("Offer ",gps.note.text)
	if gps.find_route.visible:
		gps.find_route.pressed.emit()
		while gps.request: await process_frame
	if not gps.prepare.visible or not gps.trip_path: return fail(gps.note.text)
	print("Road ",gps.note.text," length ",gps.trip_path.length," points ",gps.trip_path.points.size())
	if gps.keys.size()<90 or gps.trip_path.length<180000 or gps.trip_path.length>210000: return fail("incorrect corridor")
	if "--preview-only" in args:
		print("PASS preview")
		quit()
		return
	gps.load_missing()
	var deadline := Time.get_ticks_msec()+700000
	while gps.preparing or gps.worker:
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail("Timeout")
		OS.delay_msec(3)
	if not gps.pending: return fail(gps.note.text)
	if "--picture" in args:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/tmp/jpreview.png")
	print(gps.note.text," ",gen.transferred," bytes ",gen.attempts," requests")
	gps.accept()
	print("Guidance ",gps.guidance.text)
	if not gps.route or paused: return fail("missing route")
	if Geo.offline() and gen.attempts: return fail("network attempts")
	if "--drive" in args:
		await crossing()
		return
	print("PASS preparation")
	quit()

func crossing():
	var path:PackedVector2Array = gps.route.points
	var index := 0
	for i in range(path.size()-1):
		if path[i].y>-81960 and path[i+1].y<=-81960:
			index = i
			break
	if not index: return fail("US 93 boundary missing")
	var dir := path[index].direction_to(path[index+1])
	var at := path[index]+dir*25.
	paused = true
	gen.focus(at,true)
	var deadline := Time.get_ticks_msec()+20000
	while not gen.available(at):
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail("Cannot load crossing "+gen.failure)
	# Set up an approach with the previous grid origin. The car must rebase
	# while moving, then drive past the old northern turnaround at -81960.
	var car = game.car
	car.map_origin = Vector3(81920,0,-65536)
	game.district.position = -car.map_origin
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(at.x,gen.elevation(at.x,at.y)+.66,at.y)))
	game.street_map.reset_trail(false)
	gps.cursor = index
	paused = false
	for i in 30: await physics_frame
	var prior:Vector3 = car.map_position
	print("US 93 ",prior," ",car.surface," ",car.map_origin)
	var step := 0.
	var dirt := 0
	var air := 0
	var speed := 0.
	var before:Vector3 = car.map_origin
	var previous_speed := 0.
	for tick in 1200:
		if tick%8==0: OS.delay_msec(30)
		var point:Vector3 = car.map_position
		step = maxf(step,prior.distance_to(point))
		prior = point
		if car.surface=="dirt": dirt += 1
		if car.surface=="air": air += 1
		if car.map_origin!=before:
			print("Rebased ",point," speed ",previous_speed," -> ",car.speed_mps)
			if previous_speed<5 or absf(previous_speed-car.speed_mps)>.5: return fail("velocity lost")
			speed = car.speed_mps
			before = car.map_origin
		previous_speed = car.speed_mps
		if paused or game.edge_notice_until>game.ticks: return fail("Blocked "+gen.failure+" "+str(point)+" "+str(game.blocked_at)+" "+str(gen.tiles.keys()))
		if point.z< -82055: break
		game.pressed = "W" if car.speed_mps<17 else ""
		var heading := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var offset := (Vector2(point.x,point.z)-at).cross(dir)
		var steer := -clampf(heading.angle_to(dir)*.35+offset*.012,-.05,.05)
		if steer>car.steer+.004: game.pressed+="A"
		if steer<car.steer-.004: game.pressed+="D"
		await physics_frame
	print("Crossing ",prior," step ",step," air ",air," dirt ",dirt," trip ",game.street_map.trip_metres," remaining ",gps.remaining)
	if speed<5 or step>.45 or air or dirt or prior.z> -82055 or game.street_map.trip_metres>275 or gen.attempts: return fail("crossing")
	if not gps.route or gps.remaining>60000 or gps.remaining<40000: return fail("lost guidance")
	print("PASS crossing")
	paused = true
	var end := path[-1]
	gen.focus(end,true)
	deadline = Time.get_ticks_msec()+20000
	while not gen.available(end):
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail("Cannot load destination "+gen.failure)
	var arrival := path[-2].lerp(end,.65)
	car.recover_at(Transform3D(Basis.IDENTITY,Vector3(arrival.x,gen.elevation(arrival.x,arrival.y)+.66,arrival.y)))
	gps.cursor = path.size()-2
	game.street_map.reset_trail(false)
	paused = false
	for i in 60: await physics_frame
	print("Jackpot ",car.map_position," ",car.surface," ",gps.guidance.text," active ",gen.tiles.size())
	if paused or gps.route or car.surface!="asphalt" or not "Arrived" in gps.guidance.text or gen.attempts: return fail("arrival")
	print("PASS arrival")
	quit()
