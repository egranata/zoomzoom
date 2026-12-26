extends SceneTree
const Geo=preload("res://places/geo.gd")
var mode:=OS.get_cmdline_user_args()[-1]
var errors:=0

func check(ok:bool,reason:String):
	if not ok:
		printerr("FAIL ",reason)
		errors+=1

func _initialize(): run.call_deferred()

func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	var outside:=mode!="guard"
	var point:=Vector2(529,-12557) if outside else Vector2(532,-12457)
	var place:=Geo.unproject(Geo.region(200).origin,point)
	place.label="1st Ave NE"
	var menu=game.menu
	menu.picker.online.button_pressed=mode=="cold"
	menu.options.photo=false
	menu.start_place(place)
	var d=game.district
	var ext=game.generator()
	var deadline:=Time.get_ticks_msec()+45000
	while paused and Time.get_ticks_msec()<deadline:
		await process_frame
		if ext and ext.failure:
			print("Wait failure ", ext.failure)
			break
	if mode=="bad":
		check(paused and game.blocked_spawn and ext.attempts==0 and ext.tiles.is_empty() and ext.failure=="Outside cached coverage","corrupt cache accepted or unexpected recovery")
		print("M39 bad index errors ",errors)
		quit(int(errors>0))
		return
	if paused or not ext or game.live:
		printerr("FAIL expected attached and ready ",paused)
		quit(1)
		return
	for i in 40: await physics_frame
	var car=game.car
	print("Spawn ",car.position," ",car.surface," generator ",ext.attempts," tiles ",ext.tiles.keys())
	check(car.surface=="asphalt","spawn surface")
	check(ext.external_start==outside,"spawn logic")
	check((ext.attempts>0)==(mode=="cold"),"network attempts")
	check(car.position.distance_to(Vector3(point.x,car.position.y,point.y))<30,"off route")
	var p:=Vector2(car.position.x,car.position.z)
	var direction:=1. if outside else -1.
	var facing:=Vector2(.014,1.).normalized()*direction
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-facing.x,-facing.y)),car.position+Vector3.UP*.15))
	for i in 45: await physics_frame
	var trail:float=game.street_map.trip_metres
	var prior:Vector3=car.position
	var worst:=0.
	var peak_y:=0.
	var dirt:=0
	var air:=0
	for i in 700:
		game.pressed="W" if car.speed_mps<12 else ""
		await physics_frame
		worst=maxf(worst,car.position.distance_to(prior))
		peak_y=maxf(peak_y,absf(car.position.y-prior.y))
		if car.surface=="air": air+=1
		if car.surface=="dirt": dirt+=1
		prior=car.position
		if paused or (outside and car.position.z>-12480): break
	print("End ",car.position," paused ",paused," dirt ",dirt," air ",air," step ",worst," dy ",peak_y," delta ",game.street_map.trip_metres-trail)
	check(not air and not dirt and peak_y<.10 and worst<.5,"unstable transition")
	if outside:
		check(car.position.z>-12480 and not paused,"cannot enter installed")
		check(game.street_map.trip_metres-trail>50,"lost trip")
	else:
		check(paused and car.position.z>-12500 and car.position.z<-12490,"offline guard")
		var hold:Vector3=car.position
		check(not game.retry_scenery(),"failed retry unexpectedly resumed")
		for i in 50: await physics_frame
		check(hold==car.position and ext.attempts==0,"offline movement or request")
	print("M39 drive errors ",errors)
	quit(int(errors>0))
