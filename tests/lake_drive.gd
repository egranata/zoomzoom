extends SceneTree

const Geo = preload("res://places/geo.gd")
# Just west of Montlake and east of the 92nd Avenue lid.
const EAST := [Vector2(2293.542,-2337.4665),Vector2(9036.955,-1981.937)]
const WEST := [Vector2(9070.,-2039.4),Vector2(2306.,-2357.)]

func _initialize(): run.call_deferred()

func fail(reason:String):
	printerr("FAIL ",reason)
	quit(1)

func run():
	var ends := WEST if "--west" in OS.get_cmdline_user_args() else EAST
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed = false
	var origin:Dictionary = Geo.region(200).origin
	game.menu.start_place(Geo.unproject(origin,ends[0]))
	if not game.running or game.live or paused: return fail("start")
	for i in 60: await physics_frame
	var gps = game.gps
	gps.open()
	gps.plan(Geo.unproject(origin,ends[1]))
	while gps.worker: await process_frame
	if not gps.pending: return fail(gps.note.text)
	var path:PackedVector2Array = gps.pending.points
	print("SR 520 ",gps.note.text," segments ",path.size()-1)
	if gps.pending.length>7600 or gps.pending.length<6700: return fail("detour")
	gps.accept()
	var car = game.car
	var k := 1
	var worst := 0.
	var air := 0
	var dirt := 0
	var peak := 0.
	for i in 32000:
		await physics_frame
		var p := Vector2(car.map_position.x,car.map_position.z)
		if paused: return fail("pause %s portal %s"%[p,game.tunnel_end])
		while k<path.size()-1 and (p-path[k]).dot(path[k]-path[k-1])>=0.: k+=1
		var q := Geometry2D.get_closest_point_to_segment(p,path[k-1],path[k])
		var error := p.distance_to(q)
		worst = maxf(worst,error)
		if car.surface=="air": air += 1
		if car.surface=="dirt": dirt += 1
		peak = maxf(peak,car.speed_mps)
		if i%1200==0: print("tick ",i," at ",p," speed ",car.speed_mps," error ",error," air ",air," dirt ",dirt)
		if error>4. or (i>500 and car.speed_mps<1.): return fail("off course or stopped at %s segment %s %s"%[p,path[k-1],path[k]])
		if p.distance_to(path[-1])<4.:
			print("Finished ",p," peak ",peak," offset ",worst," air ",air," dirt ",dirt," attempts ",game.district.stream.attempts)
			quit(int(air>0 or dirt>0 or game.district.stream.attempts>0 or game.generator().attempts>0))
			return
		var target := q
		var left := clampf(car.speed_mps*.65,7.,16.)
		for j in range(k,path.size()):
			var next := target.move_toward(path[j],left)
			left -= target.distance_to(next)
			target = next
			if left<.01: break
		var facing := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var steering := -clampf(facing.angle_to(p.direction_to(target))*.48,-.14,.14)
		game.pressed = "W" if car.speed_mps<19. else ""
		if steering>car.steer+.003: game.pressed += "A"
		if steering<car.steer-.003: game.pressed += "D"
	fail("timeout")
