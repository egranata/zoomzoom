extends SceneTree
const Geo=preload("res://places/geo.gd")
const Graph=preload("res://traffic/lanes.gd")
const MERGE=Vector2(-2651.846,-135.515)
var errors:=0
func check(ok:bool,reason:String):
	if not ok:
		errors+=1
		printerr("FAIL ",reason)

func _initialize(): run.call_deferred()

func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=2
	# Keep the M5 return-to-lane scenario independent of M6 disablement.
	game.menu.options.damage=false
	game.menu.options.pedestrians=false
	game.menu.start_place(Geo.unproject(Geo.region(100).origin,MERGE))
	for i in 40: await physics_frame
	var t=game.traffic
	var car=game.car
	var e:Dictionary={}
	for item in t.graph.edges:
		if item.way=="704700830" and item.v=="137662005": e=item
	if not e:
		printerr("No I-80 approach")
		quit(1)
		return
	var s:float=e.finish-113.
	var p:=Graph.way_point(e,s+48.,1)
	var f:=Graph.way_point(e,s,1).direction_to(p)
	var y:float=game.district.roads.deck_height(p,e.way)
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(f.x,f.y)),Vector3(p.x,y+.55,p.y)))
	for i in 30: await physics_frame
	t.clear()
	t.spawn_timer=3000.
	var c=t.spawn(e,1,s,false)
	if not c:
		printerr("Could not place AI")
		quit(1)
		return
	check(not t.spawn(e,1,s+3.,false),"overlapping duplicate admitted")
	var original:int=c.get_instance_id()
	car.linear_velocity=-Vector3(f.x,0,f.y)*17.
	var reacted:=false
	var contact:=false
	var resumed:=false
	var separation:=INF
	var impulse:=0.
	var prior:Vector3=car.linear_velocity
	var angle:=1.
	for i in 420:
		await physics_frame
		if not is_instance_valid(c): break
		if c.state=="following" and c.braking: reacted=true
		if c.state=="contact" and not contact:
			print("Impact frame ",i," speed ",car.speed_mps," traffic state ",c.state)
			contact=true
		if contact and c.crash<=0 and c.speed>1.:
			resumed=true
			break
		if contact:
			# Clear the travel lane after the impact without resetting.
			game.pressed="S"
		angle=minf(angle,car.basis.y.y)
		impulse=maxf(impulse,car.linear_velocity.distance_to(prior))
		prior=car.linear_velocity
		separation=minf(separation,car.map_position.distance_to(c.at))
		check(not paused and not car.reset_pending,"unwanted penalty or reset")
	check(reacted,"no defensive braking")
	check(contact and impulse>3.,"no physical handoff")
	check(car.damage==0 and c.damage==0,"wear despite disabled damage")
	check(resumed,"AI did not resume after separation")
	check(angle>.9,"player not upright")
	check(t.cars.size()==1 and t.cars[0].get_instance_id()==original,"duplicated or removed AI")
	t.density=0.
	for i in 3: await physics_frame
	check(not is_instance_valid(c) and not t.cars,"body survives toggle")
	print("Minimum gap to centre ",separation," max velocity change ",impulse," min up ",angle," recovery ",resumed," errors ",errors)
	quit(int(errors!=0))
