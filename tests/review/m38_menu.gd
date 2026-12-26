extends SceneTree

const Geo = preload("res://places/geo.gd")
var errors := 0
var game
var menu
var picker
var calls := []
var mode := OS.get_cmdline_user_args()[-1]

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

func fresh_menu():
	if menu: menu.free()
	menu=preload("res://launcher.gd").new()
	root.add_child(menu)
	menu.selected.connect(func(n): calls.append(n))
	picker=menu.picker
	for i in 4: await process_frame

func controls():
	await fresh_menu()
	check(not picker.online.button_pressed,"default search should be offline")
	check(not find_control("Missoula") and not find_control("Seattle"),"old scenery controls")
	await click("Go")
	check(calls.is_empty(),"empty search")
	await click("ByPosition")
	check(picker.by_position.button_pressed,"radio coordinate")
	for bad in [["",""],["1e400","0"],["NaN","1"],["85","0"],["-85","0"],["0","-180"],["0","180"],["0","12x"]]:
		type_into(picker.latitude,bad[0])
		type_into(picker.longitude,bad[1])
		await click("Go")
		check(calls.is_empty(),"invalid coordinate accepted "+str(bad))
	type_into(picker.latitude,"84")
	type_into(picker.longitude,"-179.99999")
	await click("Favorite")
	check(Geo.prefs().saved.size()==1,"favorite not stored")
	await fresh_menu()
	menu.category.select(2)
	menu.category.item_selected.emit(2)
	check(menu.items.size()==1,"missing favorite")
	menu.list.item_selected.emit(0)
	await click("Favorite")
	check(Geo.prefs().saved.is_empty(),"favorite not removed")
	await click("Settings")
	var settings=menu.planner
	type_into(settings.fields.Memory,"127")
	await click("Apply")
	check(menu.planner==settings,"accepted low memory")
	type_into(settings.fields.Memory,"256")
	type_into(settings.fields.Transfer,"0")
	settings.quality.select(2)
	await click("Apply")
	check(not menu.planner,"settings failed to close")
	await fresh_menu()
	check(menu.options.memory==268435456 and menu.options.transfer==0 and menu.options.quality==2,"settings lost")
	await click("Offline")
	for i in [2,0,1]:
		await click("Region"+str(i))
		check(menu.current==i and menu.planner.choices.size()>0,"missing offline choices")
	await click("Back")
	check(menu.home.visible,"offline back")
	type_into(picker.address,"Space Needle")
	await click("Go")
	check(calls==[205],"place name search "+str(calls))
	await fresh_menu()
	menu.category.select(1)
	menu.category.item_selected.emit(1)
	check(menu.items.size()==1 and menu.items[0].label.begins_with("Space Needle"),"recent result")
	await click("Track")
	check(calls==[205,-1],"track")
	calls.clear()
	for i in 21:
		await fresh_menu()
		var p:Dictionary = menu.items[i]
		menu.list.item_selected.emit(i)
		await click("Go")
		check(calls.size()==i+1 and calls[-1]==int(p.start),"selection mismatch "+str(p)+" got "+str(calls[-1]))
	print("Suggested start ids ",calls)

func ambiguous():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/review-m38-fixture"):
		check(false,"use a disposable user directory with review-m38-fixture")
		return
	await fresh_menu()
	type_into(picker.address,"Town Pump")
	await click("Go")
	print("Town Pump matches ",picker.matches.size()," emitted ",calls)
	check(calls.is_empty() and picker.matches.size()>=2,"ambiguous local place launched first match")
	await fresh_menu()
	calls.clear()
	type_into(picker.address,"400 W Main St, Boise, ID")
	await click("Online")
	await click("Go")
	var old=picker.search
	type_into(picker.address,"no such road")
	check(not picker.search and not picker.go.disabled,"edit did not cancel")
	if is_instance_valid(old):
		picker.completed(0,200,[],JSON.stringify({"features":[]}).to_utf8_buffer(),old,"stale",false)
		check(picker.address.text=="no such road" and not picker.chosen_place,"stale response")
	await fresh_menu()
	var state=Geo.prefs()
	state.saved=[{"label":"bad start","lat":47.62,"lon":-122.338,"start":"bad"}]
	Geo.save(state)
	check(Geo.prefs().saved.is_empty() or not Geo.prefs().saved[0].has("start"),"invalid start survived")
	if Geo.prefs().saved:
		menu.start_place(Geo.prefs().saved[0])

func live(replay:bool):
	await fresh_menu()
	check(picker.online.disabled==replay,"online state mismatch")
	if not replay: await click("Online")
	type_into(picker.address,"400 W Main St, Boise, ID")
	await click("Go")
	if replay: check(not picker.search,"replay request")
	var deadline:=Time.get_ticks_msec()+18000
	while picker.search and Time.get_ticks_msec()<deadline: await process_frame
	print("Address result count ",picker.matches.size()," offline ",replay)
	check(not picker.search and picker.matches.size()>0,"search "+picker.notice.text)
	if not picker.matches: return
	var selected:Dictionary=picker.matches[0]
	check(selected.label.contains("Boise") and absf(selected.lat-43.61)<.1 and absf(selected.lon+116.2)<.1,"wrong result")
	check(calls.is_empty(),"did not confirm")
	await click("Go")
	check(calls==[300] and menu.world.lon==selected.lon and menu.world.online!=replay,"wrong fallback drive")

func regional():
	for point in [[47.6201,-122.3385,200],[40.8325,-115.7631,100],[46.8366,-114.04,0],[43.615,-116.2023,300]]:
		game=preload("res://main.tscn").instantiate()
		root.add_child(game)
		menu=game.menu
		picker=menu.picker
		for i in 3: await process_frame
		await click("ByPosition")
		type_into(picker.latitude,str(point[0]))
		type_into(picker.longitude,str(point[1]))
		await click("Go")
		check(game.running,"no drive "+str(point))
		for i in 90: await physics_frame
		var d=game.district
		print(point," live ",game.live," at ",game.car.position," surface ",game.car.surface)
		if point[2]==300:
			check(game.live and paused and d.attempts==0,"new area escaped offline")
		else:
			check(not paused and not game.live and game.car.surface=="asphalt","wrong region or road")
			if not game.live:
				var dest:Vector2=Geo.project(d.data.origin,{"lat":point[0],"lon":point[1]})
				check(dest.distance_to(Vector2(game.car.position.x,game.car.position.z))<80,"arbitrary launch ignored")
				var start:Vector3=game.car.position
				for i in 130:
					game.pressed = "W"
					await physics_frame
				check(start.distance_to(game.car.position)>4,"failed to move")
		game.free()
		paused=false
		await process_frame

func run():
	if mode=="controls": await controls()
	elif mode=="ambiguous": await ambiguous()
	elif mode in ["live","replay"]: await live(mode=="replay")
	elif mode=="regional": await regional()
	else: check(false,"bad test")
	print("M38 failures ",errors)
	quit(int(errors>0))
