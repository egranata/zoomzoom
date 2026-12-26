extends SceneTree

const Geo = preload("res://places/geo.gd")
const Router = preload("res://places/router.gd")
const RUNS = [
	[Vector2(11235,-13208),"428239630","986179115"],
	[Vector2(11144,-13169),"159942540","679646110","1029251075"],
	[Vector2(657,14998),"174582796","746395735"],
	[Vector2(715,15069),"6337786","428064426"]
]
var failures := 0

func check(ok:bool,reason:String):
	if not ok:
		failures += 1
		printerr("FAIL ",reason)

func _initialize(): run.call_deferred()

func drive(game,item:Array):
	var at:Vector2 = item[0]
	game.menu.picker.online.button_pressed = false
	game.menu.start_place(Geo.unproject(Geo.region(200).origin,at))
	if paused or not game.running or game.live:
		check(false,"No installed scenery "+item[1])
		return
	var d = game.district
	var roads := []
	var route := Curve2D.new()
	var join := 0.
	for key in item.slice(1):
		var way:Dictionary = d.roads.by_id.get(key,{})
		if not way:
			check(false,"No way "+key)
			return
		if roads:
			check(roads[-1].nodes[-1]==way.nodes[0],"Disconnected "+key)
			join = route.get_baked_length()
		for i in range(int(not roads.is_empty()),way.points.size()):
			route.add_point(Vector2(way.points[i][0],way.points[i][1]))
		roads.append(way)
	var car = game.car
	var origin:Vector2 = d.custom_start.point
	var s := route.get_closest_offset(origin)
	var finish := join+38.
	var target := route.sample_baked(finish)
	var f := Router.new().solve(origin,target,[roads])
	var r := Router.new().solve(target,origin,[roads])
	check(f.has("length") and absf(f.length-(finish-s))<1. and r.has("error"),"Wrong routing "+item[1])
	check(d.custom_start.get("road")==item[1],"Wrong start "+item[1])
	var peak := 0.
	var offset := 0.
	var previous := s
	for tick in 1100:
		await physics_frame
		if paused:
			check(false,"Missing scenery")
			return
		if tick<45: continue
		var v:Vector3 = car.map_position
		var p := Vector2(v.x,v.z)
		s = route.get_closest_offset(p)
		offset = maxf(offset,p.distance_to(route.sample_baked(s)))
		peak = maxf(peak,car.speed_mps)
		if car.surface!="asphalt" or absf(previous-s)>1. or offset>1.4 or not d.available(p):
			check(false,"Interrupted %s %s %s lateral %.2f"%[item[1],v,car.surface,offset])
			return
		previous = s
		if s>=finish: break
		var facing := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var aim := route.sample_baked(s+6.)-p+facing*1.33
		var steer:float = -atan(5.32*facing.cross(aim)/aim.length_squared())-car.steer
		game.pressed = "W" if car.speed_mps<9. else "S" if car.speed_mps>9.6 else ""
		if steer>.003: game.pressed+="A"
		if steer<-.003: game.pressed+="D"
	print(item[1]," distance ",s-route.get_closest_offset(origin)," after join ",s-join," lateral ",offset," peak ",peak)
	check(s>=finish and not d.stream.attempts and not d.extension.attempts,"Stall or network request")

func private_end(id:int,site:Vector2,ids:Array):
	var d = preload("res://missoula.gd").new(false,id==200)
	root.add_child(d)
	d.focus(site,true)
	for i in 5: await process_frame
	check(d.find_child("PrivateAhead_"+ids[0],true,false)!=null,"Missing private road sign "+ids[0])
	var roads := []
	for key in ids:
		if d.roads.by_id.has(key): roads.append(d.roads.by_id[key])
	check(roads.size()==ids.size(),"Missing approach "+ids[0])
	check(Geo.nearby(roads,site).is_empty(),"Offered private exit")
	var router = Router.new()
	router.solve(site,site+Vector2.ONE,[roads])
	check(router.pieces.is_empty(),"GPS accepts private exit")
	print("Private continuation ",ids," available public pieces ",router.pieces.size())
	d.free()

func run():
	for item in RUNS:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await drive(game,item)
		game.free()
		paused = false
		await process_frame
	await private_end(0,Vector2(-8048,48343),["1541091922","5801206"])
	await private_end(200,Vector2(-895,5690),["98239862","223565743","223565744"])
	print("Edge failures ",failures)
	quit(int(failures>0))
