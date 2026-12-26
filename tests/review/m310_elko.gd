extends "m310_ui.gd"

func run():
	var hills:bool="hills" in OS.get_cmdline_user_args()
	var start:Dictionary=Geo.places()[9 if hills else 10]
	var end:Dictionary=Geo.places()[10 if hills else 9]
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	game.menu.start_place(start)
	for i in 45: await physics_frame
	menu=game.gps
	picker=menu.picker
	print("Start ",game.car.position," road ",game.location.text)
	await key(KEY_G)
	type_into(picker.address,end.label)
	await click("Go")
	await wait_plan()
	check(menu.begin.visible and menu.pending and not menu.prepare.visible,"missing Elko route")
	check(game.generator().attempts==0 and not menu.keys,"requested raw data")
	if menu.pending:
		var route:Dictionary=menu.pending
		var points:PackedVector2Array=route.points
		var end_point:=Geo.project(game.district.data.origin,end)
		check(menu.position2().distance_to(points[0])<12 and points[-1].distance_to(end_point)<12,"unexpected snap")
		var east:=0.
		var west:=0.
		var largest:=0.
		var names:={}
		for i in range(1,points.size()):
			var name=route.names[i-1]
			var delta:=points[i]-points[i-1]
			largest=maxf(largest,delta.length())
			names[name]=names.get(name,0.)+delta.length()
			if "Eisenhower" in name:
				if delta.x>0: east+=delta.length()
				else: west+=delta.length()
		print("I-80 east ",east," west ",west," longest segment ",largest," names ",names)
		check(east>3000 and west<1,"wrong carriageway")
		check(points[0].direction_to(points[1]).dot(-Vector2(game.car.basis.z.x,game.car.basis.z.z))>.98,"initial direction")
		if hills:
			check(route.length>18000 and names.get("East Idaho Street",0)>11000,"skipped interchange detour")
		else:
			check(route.length<9000 and names.has("East Jennings Way"),"missed downtown on-ramp")
		await click("Navigate")
		print("Guidance ",menu.guidance.text)
		check(menu.route and not paused and game.street_map.route.size()>1,"failed to start")
	print("Elko errors ",errors)
	quit(int(errors>0))
