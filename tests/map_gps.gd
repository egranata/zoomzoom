extends "review/m310_ui.gd"

func run():
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.start_place(Geo.places()[0])
	for i in 8: await physics_frame
	menu = game.gps
	picker = menu.picker
	menu.open()
	var map = menu.preview
	var start:Vector2 = menu.position2()
	var origin:Dictionary = game.district.data.origin
	var needle := Geo.project(origin,Geo.places()[5])
	var wheel := Geo.project(origin,Geo.places()[6])
	check(map.center.distance_to(start)<.01 and menu.local_roads.size()>100,"no local view")
	map.picked.emit(needle)
	map.picked.emit(wheel)
	map.picked.emit(needle)
	await wait_plan()
	check(picker.by_position.button_pressed and picker.address.text.is_empty(),"coordinate mode")
	check(menu.pending and not menu.route and paused,"pin should only preview")
	if not menu.pending: quit(1); return
	check(Geo.project(origin,menu.candidate).distance_to(needle)<.1,"stale worker")
	check(menu.pending.points[-1].distance_to(needle)<50,"wrong route")
	var box := Rect2(Vector2.ZERO,map.size)
	for p in menu.pending.points:
		check(box.has_point(map.to_pixel(p)),"route outside map")
	menu.accept()
	var original:Dictionary = menu.destination
	menu.open()
	check(box.has_point(map.to_pixel(needle)),"lost active route")
	map.picked.emit(wheel)
	map.picked.emit(needle)
	menu.close()
	await wait_plan()
	check(not paused and menu.destination==original and not menu.pending and not menu.queued_pin,"queued replacement after close")
	menu.open()
	map.picked.emit(wheel)
	map.picked.emit(needle)
	type_into(picker.address,"no pending pin")
	await wait_plan()
	check(not menu.pending and not menu.queued_pin and not menu.candidate,"typing didn't cancel")
	map.picked.emit(Vector2.INF)
	check(not menu.begin.visible and not menu.save.visible,"invalid pick")
	map.picked.emit(start+Vector2(80000,0))
	check(not menu.request and not menu.download and not menu.pending,"unconfirmed download")
	check(not game.district.stream.attempts and not game.generator().attempts,"unexpected requests")
	menu.close()
	print("GPS map errors ",errors)
	quit(int(errors>0))
