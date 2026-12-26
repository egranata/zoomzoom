extends SceneTree

var game
var failures := 0
var args := OS.get_cmdline_user_args()

func _initialize():
	run.call_deferred()

func check(ok: bool, text: String):
	if not ok:
		print("FAIL ",text)
		failures += 1

func find(id: String):
	if not is_instance_valid(game.menu): return null
	for n in game.menu.find_children(id,"Control",true,false):
		if n.is_visible_in_tree(): return n
	return null

func ready(id: String) -> bool:
	var b = find(id)
	return b!=null and not b.disabled

func click(id: String):
	var b = find(id)
	if not b:
		check(false,"missing "+id)
		return
	var box: Rect2 = b.get_global_rect()
	check(root.get_visible_rect().encloses(box),"clipped "+id)
	var p := box.get_center()+Vector2(.37*box.size.x,0)
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion,true)
	for state in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = state
		root.push_input(e,true)
	for i in 2: await process_frame

func wait_for(id: String):
	var end := Time.get_ticks_msec()+30000
	while not ready(id) and Time.get_ticks_msec()<end:
		await process_frame
	check(ready(id),"timeout "+id)

func menu():
	check(ready("Track") and not find("TripPanel"),"track launch mixed with the regional planner")
	for index in [2,0,1]:
		await click("Offline")
		var area:String=["Montana","Seattle","Elko"][index]
		await click("Region"+str(index))
		check(game.menu.current==index and not ready("Track"),"wrong region for "+area)
		check(find("TripPanel")!=null,"expected planner for "+area)
		for control in ["Plans","Disk","Transfer","ApplyBudget","Back","Prepare","Refresh","Rollback","Unpin"]:
			var node = find(control)
			check(node!=null,"no "+control+" for "+area)
			if node:
				check(root.get_visible_rect().encloses(node.get_global_rect()),"clipped "+control)
		if area!="Seattle":
			await click("Back")
			check(not game.running and find("TripPanel")==null,"unexpected launch "+area)

func capture(tag: String):
	if "--picture" in args:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("XDG_DATA_HOME")+"/"+tag+".png")

func cancel():
	check(not ready("DriveOffline"),"unexpected stale pin")
	for bad in ["", "-1", "1.25", "65537", "0"]:
		find("Disk").text = bad
		await click("ApplyBudget")
		check(not ready("DriveOffline"),"bad budget pinned trip")
	find("Disk").text = "64"
	find("Transfer").text = "0"
	await click("Prepare")
	await wait_for("Prepare")
	check(not ready("DriveOffline"),"cold zero limit allowed a pin")
	find("Transfer").text = "8"
	await click("Prepare")
	var panel = find("TripPanel")
	var end := Time.get_ticks_msec()+3000
	while panel.store.stream.attempts<1 and Time.get_ticks_msec()<end:
		await process_frame
	check(not ready("Region0") and not ready("Prepare") and not ready("DriveOffline"),"launch or submit while busy")
	await click("Back")
	await wait_for("Prepare")
	check(not ready("DriveOffline") and ready("Region0"),"cancel left the wrong control state")
	check("Cancel" in panel.notice.text,"cancellation not reported")
	await click("Back")
	check(not game.running and ready("Track") and not find("TripPanel"),"cancel left settings orphaned")

func drive():
	# Keep controls from a previous region until their deferred destruction.
	# A late signal must not start the wrong car or release another trip.
	var stale = find("DriveOffline")
	var release = find("Unpin")
	game.menu.show_area(2)
	stale.pressed.emit()
	check(not game.running,"stale Seattle drive launched under Elko")
	if failures: return
	release.pressed.emit()
	await click("Region1")
	await wait_for("DriveOffline")
	if failures: return
	await click("DriveOffline")
	for i in 8: await process_frame
	check(game.running and game.district!=null,"failed to launch")
	if not game.running: return
	var d = game.district
	check(d.seattle and d.stream.offline,"wrong region or source policy")
	for i in 30: await physics_frame
	check(not paused and game.car.surface=="asphalt","spawn on cold disconnected restart")
	var start:Vector3 = game.car.position
	for i in 240:
		game.pressed="W"
		await physics_frame
	print("Drive ",start," to ",game.car.position," ",d.stream.stats)
	check(not paused and game.car.position.distance_to(start)>12,"no drive")
	check(game.car.surface=="asphalt" and d.stream.attempts==0 and d.stream.stats.bytes==0,"left pavement, attempted or fetched data")

func montana(create: bool):
	# The single Montana tab contains both city and highway options.
	for pass_number in 2:
		if pass_number: await click("Region2")
		await click("Region0")
		var picker = find("Plans")
		if not picker:
			check(false,"no Montana plans")
			return
		var title: String = picker.get_item_text(picker.selected)
		var highway := false
		for i in picker.item_count:
			if "Missoula to Hamilton" in picker.get_item_text(i): highway = true
		print("Montana ",title)
		check(highway and "Brooks through Lolo" in title,"missing highway or wrong Montana selection")
		if not create:
			check(ready("DriveOffline"),"missing Montana pin after a region switch")
	if create:
		await click("Prepare")
		await wait_for("DriveOffline")
		return
	await click("DriveOffline")
	for i in 28: await physics_frame
	if not game.running or not game.district:
		check(false,"failed to launch Montana")
		return
	var stream = game.district.stream
	print("Montana ",game.car.position," ",stream.stats)
	check(not stream.grid and stream.pinned_only and not stream.attempts and not stream.stats.bytes,"wrong Montana source")
	check(game.approach==1 and game.car.position.distance_to(Vector3(159,game.car.position.y,-85))<2,"wrong Montana start")
	check(not paused and game.car.surface=="asphalt","Montana spawn off road or paused")

func run():
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	await menu()
	if not failures:
		await capture("Planner")
		if "--create" in args:
			await wait_for("Prepare")
			await click("Prepare")
			await wait_for("DriveOffline")
			await capture("Pinned")
		elif "--mt-create" in args or "--mt-drive" in args:
			await montana("--mt-create" in args)
		elif "--cancel" in args:
			await cancel()
		elif "--drive" in args:
			await drive()
	print("Planner failures ",failures)
	if not failures: print("REVIEW OK")
	quit(int(failures>0))
