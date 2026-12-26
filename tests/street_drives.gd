extends SceneTree

const Geo = preload("res://places/geo.gd")
var errors := 0

func _initialize(): run.call_deferred()

func check(ok:bool,why:String):
	if not ok:
		printerr("FAIL ",why)
		errors += 1

func enter(picker,query:String):
	picker.address.text = query
	picker.address.text_changed.emit(query)
	picker.submit()

func drive(game,query:String,region:int,destination:String):
	var picker = game.menu.picker
	picker.online.button_pressed = false
	enter(picker,query)
	if not game.running or game.live:
		check(false,"No installed start "+query+" matches "+str(picker.matches))
		return
	var place:Dictionary = picker.chosen_place
	var d = game.district
	var want := Geo.project(d.data.origin,place)
	check(Geo.match_region(place)==region and not place.has("start"),"wrong region or preset")
	for i in 65: await physics_frame
	if paused:
		check(false,"paused "+query)
		return
	var start:Vector3 = game.car.map_position
	var error := want.distance_to(Vector2(start.x,start.z))
	check(error<1.,"wrong road "+query)
	var off := 0
	for i in 140:
		game.pressed = "W"
		await physics_frame
		if game.car.surface!="asphalt": off += 1
	game.pressed = ""
	var travelled := start.distance_to(game.car.map_position)
	print(query," offset ",error," metres ",travelled," off ",off," paused ",paused)
	check(travelled>6. and off==0 and not paused,query+" failed drive")
	if destination and not paused:
		var g = game.gps
		g.open()
		g.picker.online.button_pressed = false
		enter(g.picker,destination)
		var deadline := Time.get_ticks_msec()+20000
		while g.worker and Time.get_ticks_msec()<deadline: await process_frame
		print("GPS ",destination," ",g.note.text)
		check(not g.pending.is_empty(),"no GPS preview "+destination)
		if g.pending:
			g.accept()
			check(g.remaining>0 and not paused,"no guidance")
	check(d.stream.attempts==0 and d.extension.attempts==0,"unexpected provider calls")

func run():
	for item in [
		["Brooks St, Missoula",0,"South Reserve St, Missoula"],
		["East Front Street, Missoula",0,""],
		["Hillcrest Drive, Missoula",0,""],
		["Bandmann Bridge, Missoula",0,""],
		["Saddle Mountain Rd, Montana",0,""],
		["East Idaho St, Elko",100,"Silver St, Elko"],
		["Lamoille Hwy, Elko",100,""],
		["North 5th St, Elko",100,""],
		["5th Ave, Seattle",200,"Madison St, Seattle"],
		["Westlake Ave N, Seattle",200,""],
		["E Marginal Way S, Seattle",200,""],
		["East Duwamish Waterway Bridge, Seattle",200,""],
		["Aurora Ave N, Seattle",200,""]]:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		await drive(game,item[0],item[1],item[2])
		game.free()
		paused = false
		await process_frame
	print("Street drive failures ",errors)
	quit(int(errors>0))
