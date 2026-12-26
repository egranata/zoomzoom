extends "m310_ui.gd"
const Source=preload("res://highway_stream.gd")
const Saved=preload("res://places/saved_trips.gd")

func run():
	if not Geo.offline() or not OS.get_environment("REVIEW_TMP"): quit(2); return
	var store=Saved.new(Source.new(false,true))
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	menu=game.menu
	if "resume" in OS.get_cmdline_user_args():
		await click("SavedTrips")
		var panel=menu.planner
		check(panel.list.item_count==2 and panel.drive.disabled and panel.remove.disabled,"restart list")
		if errors: quit(1); return
		panel.list.select(0)
		panel.list.item_selected.emit(0)
		await click("Remove")
		check(panel.confirming,"missing removal confirmation")
		await key(KEY_DOWN)
		if panel.list.get_selected_items()[0]!=1:
			panel.list.select(1)
			panel.list.item_selected.emit(1)
		await click("Remove")
		check(panel.confirming and panel.list.item_count==2,"confirmation leaked across selection")
		await click("Remove")
		check(not panel.selected and panel.list.item_count==1 and panel.drive.disabled,"selection after removal")
		var data:Dictionary=store.state()
		var cap:=store._size(store._pins(data))
		check(store.set_budget(cap).ok and store._size(store._inventory())==cap,"failed to evict only unshared objects")
		var route=store.reopen(data.saved.keys()[0])
		check(not route.has("error"),"shared scenery lost")
		panel.list.select(0)
		panel.list.item_selected.emit(0)
		await click("Drive")
		for i in 120: await physics_frame
		check(game.running and not paused and game.gps.destination==route.destination and game.car.surface=="asphalt","failed resume")
		check(game.district.stream.attempts==0 and game.generator().attempts==0,"unexpected network")
		print("Resume ",game.gps.guidance.text," budget ",cap," surface ",game.car.surface)
		quit(int(errors>0)); return
	check(not FileAccess.file_exists(store.INDEX),"requires clean profile")
	if errors: quit(1); return
	var legacy={"disk":1024,"current":{},"previous":{}}
	check(store._save(legacy) and store.state().saved.is_empty(),"legacy import")
	await click("SavedTrips")
	check(menu.planner.list.item_count==0 and menu.planner.drive.disabled,"empty trips")
	await click("Back")
	menu.start_place(Geo.places()[0])
	for i in 15: await physics_frame
	menu=game.gps
	await key(KEY_G)
	for word in ["Space Needle","Seattle Great Wheel"]:
		type_into(menu.picker.address,word)
		await click("Go")
		await wait_plan()
		check(menu.save.visible and not menu.save.disabled,"missing save")
		if errors: quit(1); return
		if word=="Space Needle":
			check(menu.picker.star.text=="Save place","ambiguous place action")
			await click("Favorite")
			print("Saved place button ",menu.picker.star.text," saved ",Geo.prefs().saved)
			check(menu.picker.star.text.begins_with("Unsave") and Geo.prefs().saved.size()==1,"place was not saved")
			check(menu.pending and not store.state().saved,"place action affected GPS preview or saved trips")
			await click("Favorite")
			check(not Geo.prefs().saved and menu.pending,"place removal lost route")
			await click("SaveTrip")
			print("Low budget ",menu.note.text)
			check(menu.pending and not menu.save.disabled and not store.state().saved,"failed save lost route")
			check(store.set_budget(67108864).ok,"budget increase")
		await click("SaveTrip")
		print("Save result ",menu.note.text)
		check(menu.save.disabled and menu.pending,"successful save lost preview")
		type_into(menu.picker.address,"changed")
		check(not menu.save.visible and not menu.pending,"save stale destination")
	var data:Dictionary=store.state()
	check(data.saved.size()==2,"missing routes")
	if errors: quit(1); return
	var required:=store._size(store._pins(data))
	check(not store.set_budget(required-1).ok,"evicted pins one byte under")
	check(store.set_budget(required).ok,"failed at exact budget")
	print("Two shared drives ",required," bytes")
	quit(int(errors>0))
