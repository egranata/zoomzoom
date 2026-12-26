extends "m310_ui.gd"
const Cache=preload("res://places/drive_cache.gd")

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	menu=game.menu
	await click("Offline")
	await click("Region1")
	var panel=menu.planner
	await click("Prepare")
	var until:=Time.get_ticks_msec()+15000
	while panel.job and Time.get_ticks_msec()<until: await process_frame
	print("Prepared ",panel.notice.text)
	check(panel.start>=0 and not panel.job,"Seattle pin unavailable")
	var store=panel.store
	var sum:int=store._size(store._pins(store.state()))
	var temp:=Cache.new()
	var body:PackedByteArray="synthetic object".to_utf8_buffer()
	var spec={"sha":"synthetic object".sha256_text(),"size":body.size()}
	var path:String=store.ROOT+spec.sha+".bin"
	check(store.persist(path,body,spec),"pressure object failed to persist")
	var gen={"settings":{"photo":false},"cache":store.stream}
	FileAccess.open(store.ROOT+"world4_0_0_0.json",FileAccess.WRITE).store_string(JSON.stringify(spec))
	temp.retain(gen,Vector2i.ZERO,spec)
	var preview:=Cache.new()
	preview.retain(gen,Vector2i.ZERO,spec)
	check(store.set_budget(sum+body.size()).ok,"shared object counted twice")
	temp.release()
	check(not store.set_budget(sum).ok and FileAccess.file_exists(path),"active draft lost reservation")
	preview.release()
	check(store.set_budget(sum).ok and not FileAccess.file_exists(path),"released draft stayed pinned")
	await click("DriveOffline")
	for i in 60: await physics_frame
	check(game.running and not paused and not game.generator() and game.district.stream.pinned_only and game.car.surface=="asphalt","failed pinned start")
	menu=game.gps
	picker=menu.picker
	await key(KEY_G)
	check(picker.online.disabled,"online in pinned mode")
	type_into(picker.address,"Space Needle")
	await click("Go")
	await wait_plan()
	check(menu.begin.visible and menu.pending and not menu.prepare.visible,"no pinned GPS route")
	await click("Navigate")
	check(not paused and menu.route and game.district.stream.attempts==0,"navigation escaped offline")
	var start:Vector3=game.car.position
	for i in 160:
		game.pressed="W"
		await physics_frame
	check(not paused and game.car.position.distance_to(start)>7 and game.district.stream.attempts==0,"pinned drive stopped")
	print("Pinned errors ",errors)
	quit(int(errors>0))
