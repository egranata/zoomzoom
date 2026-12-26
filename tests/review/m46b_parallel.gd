extends SceneTree

# The northbound lane of 114th Avenue NE runs beside the southbound
# ramp. Test a real car on the side of the street nearest the bore.
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func fail(reason:String):
	printerr("FAIL ",reason)
	quit(1)

func run():
	if not OS.get_environment("XDG_DATA_HOME"): quit(2);return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var at:=Vector2(11027.6,1057.)
	game.menu.picker.online.button_pressed=false
	game.menu.start_place(Geo.unproject(Geo.region(200).origin,at))
	if paused or not game.running or game.live: return fail("start")
	var d=game.district
	var car=game.car
	var road:Dictionary=d.roads.by_id["111868971"]
	var path:=Curve2D.new()
	for i in range(road.points.size()-1,-1,-1):
		var point:Array=road.points[i]
		path.add_point(Vector2(point[0]+road.width*.25,point[1]))
	var s:=path.get_closest_offset(at)
	var p:=path.sample_baked(s)
	var yaw:=p.direction_to(path.sample_baked(s+2.))
	var y:float=d.roads.deck_height(p,road.id)
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-yaw.x,-yaw.y)),Vector3(p.x,y+.55,p.y)))
	for i in 50: await physics_frame
	var worst:=0.
	var peak:=0.
	for i in 1300:
		await physics_frame
		var q:=Vector2(car.map_position.x,car.map_position.z)
		var station:=path.get_closest_offset(q)
		worst=maxf(worst,path.sample_baked(station).distance_to(q))
		peak=maxf(peak,car.speed_mps)
		if paused or car.reset_pending or car.surface!="asphalt" or worst>1.:
			return fail("left lane at %s %s error %.2f"%[q,car.surface,worst])
		if station-s>124.:
			print("114th Avenue northbound ",station-s," m worst lateral ",worst," peak ",peak," m/s")
			quit(int(d.stream.attempts>0))
			return
		var axis:Vector2=-Vector2(car.basis.z.x,car.basis.z.z)
		var target:=q.direction_to(path.sample_baked(station+8.))
		var steer:float=-axis.angle_to(target)*.56-car.steer
		game.pressed="W" if car.speed_mps<9. else ""
		if steer>.007: game.pressed+="A"
		if steer<-.007: game.pressed+="D"
	fail("stuck at "+str(car.map_position))
