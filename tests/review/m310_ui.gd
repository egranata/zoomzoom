extends SceneTree

const Geo = preload("res://places/geo.gd")
var errors := 0
var game
var menu
var picker

func check(ok:bool,message:String):
	if not ok:
		printerr("FAIL ",message)
		errors+=1

func find_control(id:String):
	for child in menu.find_children(id,"Control",true,false):
		if child.is_visible_in_tree(): return child
	return null

func click(id:String):
	var control = find_control(id)
	if not control:
		check(false,"missing "+id)
		return
	var box:Rect2 = control.get_global_rect()
	check(root.get_visible_rect().encloses(box),"clipped "+id+" "+str(box))
	var motion := InputEventMouseMotion.new()
	motion.position=box.get_center()
	root.push_input(motion,true)
	for down in [true,false]:
		var e:=InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		e.position=motion.position
		root.push_input(e,true)
	for i in 3: await process_frame

func type_into(field:LineEdit, words:String):
	field.text=words
	field.text_changed.emit(words)

func _initialize(): run.call_deferred()

func key(code):
	for held in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=held
		root.push_input(e,true)
	await process_frame

func wait_plan():
	var limit:=Time.get_ticks_msec()+25000
	while menu.worker and Time.get_ticks_msec()<limit:
		await process_frame
	check(not menu.worker,"job not completed")
	print("Plan ",menu.note.text," nodes ",menu.pending.get("points",[]).size())

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	if "edge" in OS.get_cmdline_user_args():
		await edge()
		quit(int(errors>0))
		return
	game.menu.start_place({"label":"Denny","lat":47.6201,"lon":-122.3385})
	for i in 45: await physics_frame
	menu=game.gps
	picker=menu.picker
	await key(KEY_G)
	check(paused and menu.panel.visible,"G did not pause and open")
	type_into(picker.address,"Seattle")
	await click("Go")
	check(picker.matches.size()>1 and not menu.worker,"ambiguous search")
	type_into(picker.address,"Space Needle")
	await click("Go")
	await wait_plan()
	check(menu.begin.visible and menu.pending and not menu.route,"preview")
	type_into(picker.latitude,"91")
	type_into(picker.longitude,"-122")
	await click("Go")
	check(not menu.begin.visible and not menu.pending,"invalid replacement left old Start navigation")
	type_into(picker.latitude,"42")
	await click("Go")
	check(not menu.begin.visible and "coverage" in menu.note.text,"distant point accepted")
	type_into(picker.address,"Seattle Great Wheel")
	picker.submit()
	check(menu.worker!=null,"failed to start preview worker")
	type_into(picker.address,"Space Needle")
	await wait_plan()
	check(not menu.pending and not menu.begin.visible,"superseded worker revived preview")
	await click("Go")
	await wait_plan()
	await click("Navigate")
	check(not paused and menu.route and menu.guidance.visible and game.street_map.route.size()>1,"start failed")
	print("Guidance ",menu.guidance.text)
	check("Turn left" in menu.guidance.text and "ft" in menu.guidance.text and "remaining" in menu.guidance.text,"missing maneuver")
	var landmark:Vector2=menu.route.points[-1]
	check(game.generator().route==game.street_map.route,"no route prefetch")
	await click("GPS")
	type_into(picker.address,"Seattle Great Wheel")
	await click("Go")
	await key(KEY_ESCAPE)
	await wait_plan()
	check(not paused and not menu.panel.visible and "Space Needle" in menu.destination.get("label",""),"interrupted preview changed active destination")
	await key(KEY_G)
	type_into(picker.address,"Seattle Great Wheel")
	await click("Go")
	await wait_plan()
	await click("Navigate")
	check("Great Wheel" in menu.destination.get("label",""),"waypoint not changed")
	await key(KEY_G)
	await click("Cancel")
	check(not paused and not menu.destination and not menu.route and not menu.guidance.visible and not game.street_map.route and not game.generator().route,"cancel leaked navigation state")
	await key(KEY_G)
	type_into(picker.address,"Seattle Great Wheel")
	await click("Go")
	await wait_plan()
	await click("Navigate")
	var point:=Vector3(landmark.x,game.district.elevation(landmark.x,landmark.y)+.7,landmark.y)
	game.car.recover_at(Transform3D(Basis.IDENTITY,point))
	for i in 100:
		await physics_frame
		if menu.worker: break
	await wait_plan()
	check(menu.reroutes==1 and menu.route and menu.route.points[0].distance_to(landmark)<8,"off-route recovery")
	if menu.route:
		var previous:float=menu.remaining
		var path:PackedVector2Array=menu.route.points
		for fix in path:
			if not menu.route: break
			menu.update(fix)
			check(menu.remaining<=previous+.5,"distance increased on route")
			previous=menu.remaining
		check("Arrived" in menu.guidance.text and not menu.route and not game.street_map.route and not game.generator().route and menu.remaining==0,"arrival")
		print("Rerouted path ",path.size()," fixes ",menu.guidance.text)
	print("M310 UI errors ",errors)
	quit(int(errors>0))

func edge():
	var origin=Geo.region(200).origin
	game.menu.start_place(Geo.unproject(origin,Vector2(532,-12457)))
	for i in 45: await physics_frame
	menu=game.gps
	picker=menu.picker
	await key(KEY_G)
	var end:=Geo.unproject(origin,Vector2(529,-12557))
	type_into(picker.latitude,str(end.lat))
	type_into(picker.longitude,str(end.lon))
	await click("Go")
	check(menu.prepare.visible and not menu.begin.visible and not menu.worker,"no prepare offer")
	await click("Prepare")
	var deadline:=Time.get_ticks_msec()+10000
	while menu.preparing and Time.get_ticks_msec()<deadline: await process_frame
	print("Prepare feedback ",menu.note.text)
	check(menu.prepare.visible and "cached" in menu.note.text and game.generator().attempts==0,"offline preparation")
	await click("Close")
	check(not paused and not menu.panel.visible and not game.generator().requested and not menu.route,"cancel preparation")
	print("M310 boundary errors ",errors)
