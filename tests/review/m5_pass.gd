extends SceneTree

# Park in the outer lane of the westbound I-80 straight, watch a real AI
# approach, then check the same maneuver with local lane-change restrictions.
const Geo=preload("res://places/geo.gd")
const Graph=preload("res://traffic/lanes.gd")
var errors:=0

func check(ok:bool,message:String):
	if ok: return
	errors+=1
	printerr("FAIL ",message)

func _initialize(): run.call_deferred()
func run():
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=2
	game.menu.options.pedestrians=false
	var p:=Geo.unproject(Geo.region(100).origin,Vector2(-2015.,-418.))
	game.menu.start_place(p)
	for i in 20: await physics_frame
	var t=game.traffic
	var e:Dictionary={}
	for item in t.graph.edges:
		if item.way=="704700830" and item.v=="137662005": e=item
	if not e:
		printerr("No test road")
		quit(1)
		return
	var station:=300.
	var at:=Graph.way_point(e,station,1)
	var f:=at.direction_to(Graph.way_point(e,station+10.,1))
	var h:float=game.district.roads.deck_height(at,e.way)
	game.car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-f.x,-f.y)),Vector3(at.x,h+.55,at.y)))
	for j in 30: await physics_frame
	game.car.freeze=true
	t.clear()
	t.spawn_timer=900.
	var car=t.spawn(e,1,station-93.,false)
	if not car:
		printerr("Unable to spawn AI")
		quit(1)
		return
	# Change the copy carried by the approach, leaving the map untouched.
	e.tags=e.tags.duplicate()
	for value in ["yes|no","yes|only_right","yes|not_left"]:
		e.tags["change:lanes:forward"]=value
		check(not t.pass_slow(car) and car.lane==1,"ignored "+value)
	e.tags.erase("change:lanes:forward")
	e.tags.overtaking="no"
	check(not t.pass_slow(car),"ignored overtaking restriction")
	e.tags.erase("overtaking")
	var closest:=INF
	var moved:=false
	var braked:=false
	var ahead:=false
	for i in 660:
		await physics_frame
		if not is_instance_valid(car): break
		var rel:Vector2=car.point()-at
		closest=minf(closest,rel.length())
		if car.braking: braked=true
		if car.passed and car.lane==0: moved=true
		if rel.dot(f)>8.:
			ahead=true
			break
	check(braked and ahead and moved,"failed to brake, change lanes or overtake")
	check(closest>2.7 and is_instance_valid(car) and car.crash<=0.,"clipped parked car")
	print("Pass, braked ",braked," moved ",moved," ahead ",ahead," closest ",closest," failures ",errors)
	quit(int(errors>0))
