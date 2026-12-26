extends SceneTree

# Drive across the service lane under a Boise canopy using cached aerial tiles.
func _initialize(): run.call_deferred()

func fail(reason:String):
	printerr(reason)
	quit(1)

func run():
	var geo = preload("res://places/geo.gd")
	if not geo.offline(): return fail("Requires --offline-cache")
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.start_place(geo.coordinates("43.615","-116.2023"))
	var d = game.generator()
	var deadline := Time.get_ticks_msec()+25000
	while paused and Time.get_ticks_msec()<deadline: await process_frame
	if paused: return fail("Missing Boise cache")
	var a:Vector2 = Vector2(.89086914,1.72216797)*d.span
	var b:Vector2 = Vector2(.88012695,1.72167969)*d.span
	var dir := a.direction_to(b)
	d.focus(a,true)
	while not d.available(a):
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail("Missing southern tile")
	var car = game.car
	var start := a+dir*2.
	var pose := Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(start.x,d.elevation(start.x,start.y)+.66,start.y))
	car.recover_at(pose)
	for i in 60: await physics_frame
	for i in 270:
		game.pressed = "W"
		await physics_frame
		var at := Vector2(car.position.x,car.position.z)
		if paused or car.surface!="asphalt" or absf(dir.cross(at-start))>1.:
			return fail("Lost lane at %s on %s"%[at,car.surface])
		if dir.dot(at-start)>14.:
			print("PASS forecourt ",start," to ",at," speed ",car.speed_mps)
			quit(int(d.attempts!=0))
			return
	fail("Blocked at "+str(car.position))
