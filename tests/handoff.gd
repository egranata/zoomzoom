extends SceneTree
const Geo = preload("res://places/geo.gd")
var args := OS.get_cmdline_user_args()

func _initialize(): run.call_deferred()
func fail(s:String):
	printerr("FAIL ",s)
	quit(1)

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var reverse := "--return" in args
	var origin:Dictionary = Geo.region(200).origin
	var source := Vector2(-1476.,-12610.) if reverse else Vector2(-1475.,-12435.)
	var place := Geo.unproject(origin,source)
	game.menu.picker.online.button_pressed = not Geo.offline()
	game.menu.options.photo = false
	game.menu.start_place(place)
	if game.live or not game.district.extension: return fail("Missing bridge")
	var gen = game.generator()
	if not reverse: game.car.freeze = true
	var start := Time.get_ticks_msec()
	while paused or gen.thread or not gen.tiles.has(gen.cell(Vector2(-1476,-12510))):
		await process_frame
		if gen.failure or Time.get_ticks_msec()-start>45000: return fail("Tile "+gen.failure)
	var car = game.car
	car.freeze = false
	car.recover_at(Transform3D(Basis(Vector3.UP,PI if reverse else 0.),car.start_transform.origin))
	for i in 30: await physics_frame
	var p:Vector3 = car.position
	print("Start ",p," ",car.surface," ",gen.stats)
	if p.distance_to(Vector3(source.x,p.y,source.y))>25: return fail("Bad start")
	var dir := -1. if not reverse else 1.
	var step := 0.
	var dz := 0.
	var dirt := 0
	var air := 0
	for tick in 2400:
		if paused or game.car!=car or game.tunnel_end: return fail("Unexpected pause or reset")
		var q:Vector3 = car.position
		step = maxf(step,p.distance_to(q))
		dz = maxf(dz,absf(p.y-q.y))
		p = q
		if car.surface=="dirt":
			dirt+=1
			if dirt<6: print("dirt ",p)
		if car.surface=="air": air+=1
		var heading := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var target := Vector2(-1476.+(p.z+12500.)*.004,p.z+dir*18.)
		var steer := -heading.angle_to(Vector2(p.x,p.z).direction_to(target))*.34
		var keys := "W" if car.speed_mps<14 else ""
		if steer>car.steer+.006: keys+="A"
		if steer<car.steer-.006: keys+="D"
		game.pressed = keys
		if tick%240==0: print(tick," ",p," ",car.surface," ",car.speed_mps)
		if (p.z+12500.)*dir>70:
			if step>.5 or air or dirt or (Geo.offline() and gen.attempts): return fail("step %s air %s dirt %s"%[step,air,dirt])
			print("PASS ",p," step ",step," rise ",dz," bytes ",gen.transferred," trip ",game.street_map.trip_metres)
			quit()
			return
		await physics_frame
	fail("Stalled")
