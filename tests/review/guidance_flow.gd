extends SceneTree
const Geo=preload("res://places/geo.gd")
var failures:=0
var checked:=0

func check(ok:bool,label:String):
	checked+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1
func _initialize(): run.call_deferred()

func highway(sign):
	var frame:={"mercator":true,"lon":-116.25,"lat":43.61,"east_per_degree":80590.,"north_per_degree":111319.49}
	var points:=[]
	for x in [0.,12000.,36000.]:
		var point:=Geo.unproject(frame,Vector2(x,0))
		points.append([point.lon,point.lat])
	var end:=Geo.unproject(frame,Vector2(36000,0))
	var router=preload("res://places/highway.gd").new(frame,Vector2.ZERO,end)
	var depart:={"name":"","geometry":{"coordinates":points.slice(0,2)},"maneuver":{"type":"depart"}}
	var long_name:="Right Fork of the Northwest Highway · Westbound onto Left Avenue\nStation"
	for name in [long_name,"M".repeat(120),""]:
		var step:={"name":name,"geometry":{"coordinates":points.slice(1)},"maneuver":{"type":"off ramp","modifier":"slight left"}}
		var data:=JSON.stringify({"code":"Ok","routes":[{"legs":[{"steps":[depart,step]}]}]},"",true,true)
		var route:Dictionary=router.parse(data.to_utf8_buffer())
		var expected:String="Exit slight left · "+(name.left(70) if name else "the road")
		check(route.get("turns",{}).get(1,"")==expected,"provider text cap "+expected)
		sign.navigate(route.turns[1],"7.5 mi","22.4 mi")
		check(sign.maneuver=="exit slight left","wrong exit arrow "+sign.maneuver)
		check(not "\n" in sign._title.text and sign.text.contains(expected),"bad title or transcript "+sign.text)

func run():
	if not OS.get_environment("XDG_DATA_HOME"):
		quit(2)
		return
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.photo=false
	game.menu.options.online=false
	game.menu.start_place(Geo.places()[18])
	for i in 3: await physics_frame
	var gps=game.gps
	var sign=gps.guidance
	check(not sign.visible and game.running,"initial guidance")
	highway(sign)
	var p:Vector2=gps.position2()
	var d:=Vector2(0,-1)
	game.car.basis=Basis.IDENTITY
	var candidate:Dictionary=Geo.unproject(game.district.data.origin,p+d*200.)
	for sample in [[Vector2.RIGHT,"Turn right","Left Fork Drive"],[Vector2.LEFT,"Turn left","Bright Road"],[-d,"Make a U-turn","Left Fork Road"]]:
		var leg:Vector2=sample[0]
		gps.candidate=candidate
		gps.pending={"points":PackedVector2Array([p,p+d*300.,p+d*300.+leg*100.]),"names":["Approach",sample[2]+" Southbound Northwest Avenue"],"length":400.}
		gps.accept()
		check(sign.visible and sign.is_visible_in_tree(),"start visibility")
		check(sign.text=="984 ft   "+sample[1]+" onto "+sample[2]+" Southbound Northwest Avenue\n0.2 mi remaining","transcript "+sign.text)
		check(sign.maneuver==sample[1].to_lower(),"road confused with direction "+sign.maneuver)
		check(not sign.get_global_rect().intersects(game.location_panel.get_global_rect()),"location overlap")
		check(not sign.get_global_rect().intersects(game.banner.get_global_rect()),"banner overlap")
		check(not sign.get_global_rect().intersects(game.street_map.get_global_rect()),"map overlap")
		check(Rect2(0,0,1280,720).encloses(sign.get_global_rect()),"offscreen")
		game.car.basis=Basis(Vector3.UP,PI)
		gps.update(p)
		check("Turn around" in sign.text and sign._distance.text.is_empty(),"wrong-way distance")
		game.car.basis=Basis.IDENTITY
		gps.update(p+d*299.)
		check(sign.maneuver=="continue to destination","stale near turn "+sign.text)
		gps.update(p+d*300.+leg*88.)
		check(sign.visible and sign.text=="Arrived at destination" and not gps.route and not gps.remaining,"arrival")
		gps.stop()
		check(not sign.visible and game.banner.position.y==77,"end guidance")
	gps.candidate=candidate
	gps.pending={"points":PackedVector2Array([p,p+d*301.,p+d*390.]),"names":["",""],"turns":{1:"Merge right · Left Fork Drive"},"length":390.}
	gps.accept()
	check(sign.maneuver=="merge right" and sign._distance.text=="0.2 mi","explicit maneuver "+sign.text)
	gps.plan({"lat":84.,"lon":1.,"label":"Outside"},true)
	check(sign.maneuver=="warning" and "Outside" in sign.text and not sign._distance.text,"outside coverage")
	gps.finish_plan({"error":"review route failure"})
	check(sign.maneuver=="warning" and "Off route" in sign.text and "mapped road" in sign.text and game.street_map.route.is_empty(),"off-route error")
	gps.update(p)
	check(sign.maneuver=="merge right" and sign._distance.text=="0.2 mi","stale warning")
	gps.open()
	check(paused and gps.panel.visible and gps.cancel.visible,"open while active")
	gps.close()
	check(not paused and sign.visible and "Merge right" in sign.text,"close lost guidance")
	gps.open()
	gps.cancel.pressed.emit()
	check(not paused and not sign.visible and not gps.route,"cancel")
	gps.candidate=candidate
	gps.pending={"points":PackedVector2Array([p]),"names":[],"length":0.}
	gps.accept()
	check(sign.visible and sign.maneuver=="arrived","zero-length route")
	game.show_menu()
	await process_frame
	check(not game.running and not is_instance_valid(sign),"sign survived drive")
	print(checked," guidance flow checks, failures ",failures)
	quit(int(failures>0))
