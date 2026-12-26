extends SceneTree
const District = preload("res://missoula.gd")
const Router = preload("res://places/router.gd")
# Independently read from the Seattle complete-ways snapshot. Multiple
# OSM ways can share a single physical lid.
const BORES := {
	Vector2(2470,-2385):["424807773","1249280748","981053037","1097566102","1097566104"],
	Vector2(7360,-1582):["289155700","290255690","413192318","566433353","826002196","826002197"],
	Vector2(8160,-1443):["289155716","310013767"],
	Vector2(8938,-1952):["290255685","310013768","913036483","913036484","913036485","913036486"],
	Vector2(8188,4114):["160643778"]
}
# Segment intersections between new bores and existing OSM streets.
const CROSSINGS := [
	Vector2(2385.25,-2351.09),
	Vector2(2398.52,-2356.11),
	Vector2(2381.66,-2359.97),
	Vector2(2395.41,-2363.97),
	Vector2(2551.33,-2387.83),
	Vector2(2551.51,-2419.15),
	Vector2(2374.07,-2378.66),
	Vector2(2519.84,-2411.74),
	Vector2(2388.12,-2382.38),
	Vector2(2557.11,-2436.28),
	Vector2(7329.67,-1614.94),
	Vector2(7387.72,-1553.51),
	Vector2(7333.38,-1572.36),
	Vector2(7401.61,-1548.87),
	Vector2(8183.09,-1433.95),
	Vector2(8109.99,-1424.26),
	Vector2(8138.07,-1426.48),
	Vector2(8148.11,-1427.8),
	Vector2(8178.78,-1433.04),
	Vector2(8919.15,-1926.3),
	Vector2(8899.14,-1916.93),
	Vector2(8182.36,-1456.06),
	Vector2(8179.67,-1455.5),
	Vector2(8139.61,-1448.67),
	Vector2(8916.02,-1970.14),
	Vector2(8893.54,-1960.01),
	Vector2(8912.48,-1968.54),
]
var crossings := 0
var failures := 0
var samples := 0
var worst := 0.
var roads := {}

func _initialize(): run.call_deferred()
func check(ok:bool,msg:String):
	if not ok:
		if failures<20: printerr("FAIL ",msg)
		failures+=1

func v(pair:Array) -> Vector2:
	return Vector2(pair[0],pair[1])

func sample(d,way,center:Vector2,lateral:float,bridge:=false):
	var space:PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
	var prior := Vector3.INF
	for i in range(1,way.points.size()):
		var a := v(way.points[i-1])
		var b := v(way.points[i])
		var count := ceili(a.distance_to(b)/1.5)
		for j in count:
			var p := a.lerp(b,(j+.5)/count)+a.direction_to(b).orthogonal()*lateral
			if bridge and p.x<6300.: continue
			var deck:float = d.roads.deck_height(p,way.id)
			var point := Vector3(p.x-center.x,deck,p.y-center.y)
			var below := space.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*.7,point-Vector3.UP*.7))
			var above := space.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP,point+Vector3.UP*7.))
			samples+=1
			check(below and below.collider.get_meta("surface","asphalt")=="asphalt","road "+way.id+" "+str(p))
			if not bridge: check(above and above.position.y-deck>3.,"ceiling "+way.id+" "+str(p)+" "+str(above.get("position")))
			if not below: continue
			if p.x>8930 and way.id in ["290255685","913036484","913036483","290255687"]:
				check(absf(below.position.y-deck)<.25,"crest mismatch "+way.id+" "+str(p)+" "+str(below.position.y-deck))
			var hit:Vector3 = below.position
			if prior.is_finite():
				var run := Vector2(hit.x-prior.x,hit.z-prior.z).length()
				worst = maxf(worst,absf(hit.y-prior.y)/run)
				check(absf(hit.y-prior.y)<.18*run+.05,"step "+way.id+" "+str(p))
			prior = hit

func route(first:String,last:String,minimum:float):
	if not roads.has(first) or not roads.has(last):
		check(false,"Missing approaches "+first+" "+last)
		return
	var a := v(roads[first].points[0]).lerp(v(roads[first].points[1]),.5)
	var b := v(roads[last].points[-2]).lerp(v(roads[last].points[-1]),.5)
	var path := Router.new().solve(a,b,[roads.values()])
	print(first," to ",last," ",path.get("length",path.get("error")))
	check(path.get("length",0)>minimum and path.get("length",INF)<minimum*1.6,"route "+first)

func run():
	if not OS.get_environment("XDG_DATA_HOME"): quit(2); return
	var d = District.new(false,true)
	root.add_child(d)
	for center in [Vector2(2470,-2385),Vector2(5000,-2050),Vector2(6800,-1750),Vector2(7360,-1582),Vector2(8160,-1443),Vector2(8938,-1952),Vector2(8188,4114),Vector2(2470,-2385)]:
		d.focus(center,true)
		d.position = -Vector3(center.x,0.,center.y)
		for i in 4: await physics_frame
		for way in d.roads.by_id.values():
			if way.tags.highway in ["motorway","motorway_link"]:
				roads[way.id]=way
		if center.x==6800:
			for id in ["540527769","738066017","566433355","411940573","566433357","413207137","459077547","566433356","566433359"]:
				check(d.roads.by_id.has(id),"missing Medina approach "+id)
				if d.roads.by_id.has(id):
					for side in [-.77,0.,.77]: sample(d,d.roads.by_id[id],center,side,true)
			print("Medina worst ",worst)
		if center.x==8938:
			for side in [-.77,0.,.77]: sample(d,d.roads.by_id["290255687"],center,side,true)
		for id in BORES.get(center,[]):
			check(d.roads.by_id.has(id),"missing mounted way "+id)
			if not d.roads.by_id.has(id): continue
			var way:Dictionary = d.roads.by_id[id]
			check(way.forward>0 and way.backward==0,"bad direction "+id)
			var a := v(way.points[0])
			var b := v(way.points[-1])
			check("error" in Router.new().solve(b,a,[[way]]),"reverse travel allowed "+id)
			check("length" in Router.new().solve(a,b,[[way]]),"closed way "+id)
			var prior := way.duplicate(true)
			prior.erase("covered")
			check("error" in Router.new().solve(a,b,[[prior]]),"legacy tunnel opened "+id)
			for side in [-.77,0.,.77]: sample(d,way,center,side)
		for portal in d.roads.open_portals:
			var present := false
			for way in d.roads.by_id.values():
				if way.get("covered",false) and v(way.points[0])==portal:
					present = true
					break
			check(present,"stale portal after retirement "+str(portal))
		for p in CROSSINGS:
			if center.distance_to(p)>200.: continue
			var point := Vector3(p.x-center.x,d.elevation(p.x,p.y),p.y-center.y)
			var space:PhysicsDirectSpaceState3D = d.get_world_3d().direct_space_state
			var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*15.,point+Vector3.UP*5.25)
			var upper := space.intersect_ray(ray)
			check(upper and upper.collider.get_meta("surface","asphalt")=="asphalt","upper crossing "+str(p))
			crossings+=1
		print("Probed ",center," samples ",samples," failures ",failures)
	route("40416108","290255687",6500.)
	route("459088310","424636846",6500.)
	route("160643780","160634175",180.)
	check(d.stream.attempts==0,"unexpected network")
	print("Samples ",samples," crossings ",crossings," worst grade ",worst," failures ",failures)
	d.free()
	quit(int(failures>0))
