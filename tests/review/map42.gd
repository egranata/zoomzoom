extends "m310_ui.gd"

var observed:Array[Vector2]=[]
var previous:=Vector2.ZERO

func mouse_move(p:Vector2,held:=false):
	var e:=InputEventMouseMotion.new()
	e.position=p
	e.global_position=p
	e.relative=p-previous
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e,true)
	previous=p

func button_at(p:Vector2,pressed:bool,which:=MOUSE_BUTTON_LEFT):
	var e:=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.pressed=pressed
	e.button_index=which
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if which==MOUSE_BUTTON_LEFT and pressed else 0
	root.push_input(e,true)

func tap(p:Vector2,which:=MOUSE_BUTTON_LEFT):
	mouse_move(p)
	button_at(p,true,which)
	button_at(p,false,which)

func drag(p:Vector2,delta:Vector2):
	mouse_move(p)
	button_at(p,true)
	for i in range(1,6): mouse_move(p+delta*(float(i)/5.),true)
	button_at(p+delta,false)

func watched(map):
	map.picked.connect(func(p): observed.append(p))

func fit(map):
	for control in map.find_children("*","Button",true,false):
		if "fit" in control.text.to_lower() or "fit" in control.name.to_lower():
			tap(control.get_global_rect().get_center())
			await process_frame
			return
	check(false,"missing Fit button")

func sample(p:Vector2)->Vector2:
	var n:=observed.size()
	tap(p)
	check(observed.size()==n+1,"wrong pick count at "+str(p))
	return observed.back() if observed else Vector2.INF

func camera():
	var map=load("res://places/preview_map.gd").new()
	root.add_child(map)
	map.size=Vector2(548,391)
	map.position=Vector2(120,130)
	watched(map)
	var start:=Vector2(91888.15,-127611.2)
	var road:=PackedVector2Array()
	map.set_view(start,Vector2.INF,road,road)
	await process_frame
	var center:Vector2=map.get_global_rect().get_center()
	var p:=center+Vector2(-63,45)
	var a:=sample(center)
	var b:=sample(p)
	check(a.distance_to(start)<.1 and b.x<a.x and b.y>a.y,"local orientation and origin")
	var n:=observed.size()
	tap(map.get_node("ZoomIn").get_global_rect().get_center())
	check(map.zoom>.6 and map.center==start and observed.size()==n,"+ button leaked click")
	tap(map.get_node("ZoomOut").get_global_rect().get_center())
	check(is_equal_approx(map.zoom,.6) and map.center==start and observed.size()==n,"- button leaked click")
	button_at(p,true)
	map.hide()
	map.show()
	button_at(p,false)
	check(observed.size()==n,"interrupted press picked")
	button_at(p,true)
	tap(p,MOUSE_BUTTON_WHEEL_UP)
	button_at(p,false)
	check(observed.size()==n,"scroll during click picked")
	await fit(map)
	tap(p,MOUSE_BUTTON_WHEEL_UP)
	check(n==observed.size(),"wheel picked")
	check(sample(p).distance_to(b)<.1,"cursor anchor moved")
	var z:=sample(center)
	check(z.distance_to(b)<a.distance_to(b),"no zoom")
	var offset:=Vector2(95,-80)
	drag(p,offset)
	check(sample(p+offset).distance_to(b)<.1,"drag transform")
	n=observed.size()
	drag(p,Vector2(-390,0))
	drag(p,Vector2(0,18))
	tap(p,MOUSE_BUTTON_RIGHT)
	check(n==observed.size(),"drag or right click picked")
	await fit(map)
	check(sample(center).distance_to(a)<.1 and sample(p).distance_to(b)<.1,"Fit reset")
	var far:=Vector2(-84000,13800)
	map.set_view(start,far,PackedVector2Array([start,far]),road)
	await process_frame
	var middle:=sample(center)
	var e:=sample(center+Vector2(165,0))
	print("Fitted center ",middle," expected ",(start+far)*.5," east ",e)
	check(middle.distance_to((start+far)*.5)<2 and e.distance_to(middle)>30000,"long fit")
	var anchor:=sample(p)
	for i in 90: tap(p,MOUSE_BUTTON_WHEEL_UP)
	var peak:=sample(center)
	for i in 180: tap(p,MOUSE_BUTTON_WHEEL_DOWN)
	var wide:=sample(center)
	check(peak.is_finite() and wide.is_finite() and wide.distance_to(anchor)>peak.distance_to(anchor),"zoom limits")
	await fit(map)
	check(sample(center).distance_to(middle)<.1,"Fit after wheel stress")
	map.selectable=false
	n=observed.size()
	tap(p)
	drag(p,offset)
	tap(center,MOUSE_BUTTON_WHEEL_UP)
	await fit(map)
	check(observed.size()==n,"read-only pick leaked")
	print("Camera ",errors," errors, ",observed.size()," picks")
	map.queue_free()

func run():
	var args:=OS.get_cmdline_user_args()
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/map42-disposable"): quit(2);return
	if Geo.offline()==("far" in args): quit(2);return
	if "camera" in args:
		await camera()
	else:
		game=preload("res://main.tscn").instantiate()
		root.add_child(game)
		for i in 3: await process_frame
		menu=game.menu
		if "saved" in args: await saved()
		elif "far" in args: await far_pin()
		else: await gps()
	print("MAP42 errors ",errors)
	quit(int(errors>0))

func gps():
	game.menu.start_place(Geo.places()[0])
	for i in 30: await physics_frame
	menu=game.gps
	picker=menu.picker
	await key(KEY_G)
	var map=menu.preview
	watched(map)
	var center:Vector2=map.get_global_rect().get_center()
	var first:=center+Vector2(0,83)
	var origin:Dictionary=game.district.data.origin
	var car:Vector3=game.car.map_position
	var goal:=sample(first)
	await wait_plan()
	if not menu.pending:
		check(false,"no map preview")
		return
	check(menu.candidate and Geo.project(origin,menu.candidate).distance_to(goal)<.25,"clicked coordinates")
	check(picker.by_position.button_pressed and Geo.project(origin,Geo.coordinates(picker.latitude.text,picker.longitude.text)).distance_to(goal)<.25,"wrong picker state")
	check(paused and game.car.map_position==car and not menu.route,"started while previewing")
	var candidate:Dictionary=menu.candidate.duplicate()
	var preview:Dictionary=menu.pending.duplicate()
	drag(center,Vector2(-150,71))
	tap(first,MOUSE_BUTTON_WHEEL_DOWN)
	await fit(map)
	check(observed.size()==1 and menu.candidate==candidate and menu.pending==preview,"preview controls changed route")
	await click("SaveTrip")
	check(menu.save.disabled,"failed to save pin")
	await click("Navigate")
	check(menu.destination==candidate and menu.route and not paused,"did not navigate to pin")
	await key(KEY_G)
	var second:=sample(center+Vector2(110,-70))
	await key(KEY_ESCAPE)
	await wait_plan()
	check(menu.destination==candidate and not menu.panel.visible and not paused,"dismissal replaced active pin")
	await key(KEY_G)
	type_into(picker.address,"Space Needle")
	await click("Go")
	await wait_plan()
	check(menu.pending and menu.candidate.label.begins_with("Space Needle"),"address after map")
	await click("SaveTrip")
	check(menu.save.disabled,"failed to save 2nd")
	tap(center+Vector2(-72,52))
	tap(center+Vector2(102,-60))
	await wait_plan()
	check(menu.pending and menu.candidate and Geo.project(origin,menu.candidate).distance_to(observed.back())<.25,"superseded map request came back")
	type_into(picker.latitude,"88")
	check(not menu.pending and not menu.begin.visible and not menu.save.visible,"edit left stale actions")
	await key(KEY_ESCAPE)
	check(not game.district.stream.attempts and not game.generator().attempts and not picker.search and not menu.request,"unexpected network")
	print("GPS clicked ",goal," and ",second," from ",car," requests ",game.generator().attempts)

func saved():
	await click("SavedTrips")
	var panel=menu.planner
	check(panel.list.item_count==2,"expected two saved drives")
	if errors:return
	var map=panel.preview
	watched(map)
	var targets:=[]
	for index in 2:
		var r:Rect2=panel.list.get_item_rect(index)
		targets.append(panel.list.global_position+r.get_center())
	tap(targets[0])
	await process_frame
	check(panel.selected==panel.ids[0] and not panel.drive.disabled and map.visible,"first drive")
	var center:Vector2=map.get_global_rect().get_center()
	tap(center)
	drag(center,Vector2(153,-60))
	tap(center,MOUSE_BUTTON_WHEEL_UP)
	await fit(map)
	check(not observed and panel.selected==panel.ids[0] and not game.running,"map edited saved trip")
	await click("Remove")
	check(panel.confirming,"confirmation")
	tap(targets[1])
	await process_frame
	check(not panel.confirming and panel.selected==panel.ids[1] and not panel.drive.disabled,"selection stale")
	var old:String=panel.selected
	var file:String=panel.store.ROOT+old+".bin"
	if not FileAccess.file_exists(file):check(false,"missing snapshot");return
	FileAccess.open(file,FileAccess.WRITE).store_string("corrupt")
	await click("Drive")
	check(not game.running,"launched stale route after corruption")
	tap(targets[0])
	tap(targets[1])
	await process_frame
	print("Corrupt preview state ",panel.note.text)
	check(panel.selected==old and not panel.remove.disabled and not game.running and not map.visible and panel.drive.disabled,"cannot remove damaged trip")
	await click("Remove")
	await click("Remove")
	check(panel.list.item_count==1 and not panel.selected and panel.drive.disabled,"removal stale")
	tap(targets[0])
	await process_frame
	await click("Drive")
	for i in 30: await physics_frame
	check(game.running and game.gps.route and not paused and not game.district.stream.attempts and not game.generator().attempts,"cannot launch intact trip")

func far_pin():
	game.menu.start_place(Geo.places()[0])
	for i in 30:await physics_frame
	menu=game.gps
	await key(KEY_G)
	var map=menu.preview
	watched(map)
	var center:Vector2=map.get_global_rect().get_center()
	menu.picker.online.button_pressed=true
	for i in 35:tap(center,MOUSE_BUTTON_WHEEL_DOWN)
	var point:=sample(center+Vector2(-170,-30))
	await process_frame
	print("Far point ",point," ",menu.note.text)
	check(menu.find_route.visible and not menu.request and not menu.worker and not menu.pending and not menu.route and not game.generator().attempts,"auto-request or no confirmation")
	for i in 90:drag(center,Vector2(350,0))
	var outside:=sample(center)
	check(not game.driving_bounds().has_point(outside),"test didn't reach world boundary")
	check(not menu.candidate and not menu.pending and not menu.find_route.visible and not menu.begin.visible and not menu.request,"out-of-bounds click left stale route")
	await fit(map)
	check(map.center.distance_to(menu.position2())<.1,"Fit did not return to car")
	check(not game.generator().attempts and not menu.request and not menu.picker.search,"network request after pin")
