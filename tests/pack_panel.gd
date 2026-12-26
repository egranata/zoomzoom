extends "review/m36_menu.gd"

# Seed real regional packs from the installed files, then use the storage
# controls. Never point this test at the player's normal data directory.
func run():
	var home := OS.get_environment("XDG_DATA_HOME")
	if not home or not FileAccess.file_exists(home+"/pack-test"):
		printerr("Requires a disposable XDG_DATA_HOME with pack-test marker")
		quit(2)
		return
	var source = preload("res://highway_stream.gd")
	var model = preload("res://trip_store.gd")
	for region in [0,2,1]:
		var store = model.new(source.new(region==2,region==1))
		for plan in store.plans().slice(0,2 if region==1 else 1):
			var result:Dictionary = store.apply(plan,64*1048576,32*1048576)
			check(result.ok and not result.attempts,result.message)
	# Add an actual unpinned Elko band if available.
	var extra = model.new(source.new(true))
	var pins:Dictionary = extra._pins(extra.state())
	for id in extra.stream.manifest.bands:
		var spec:Dictionary = extra.stream.manifest.bands[id]
		if pins.has(spec.sha): continue
		check(extra.stream.prepare(id,spec).saved,"failed to cache a spare band")
		break
	if failures: quit(1); return
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	await click("Offline")
	await click("Storage")
	var page = game.menu.planner
	check(page.entries.size()>=4 and page.totals.reclaimable>0,"missing entries or spare band")
	await click("Verify")
	await wait_for("Verify")
	check(page.verified and page.totals.ok,"verification did not finish")
	var rollback := -1
	for i in page.entries.size():
		var entry:Dictionary = page.entries[i]
		if entry.slot=="previous": rollback = i
		check(entry.missing==0,"damaged installed data")
	if rollback<0: printerr("No rollback"); quit(1); return
	page.list.select(rollback)
	page.list.item_selected.emit(rollback)
	await capture("Storage")
	var before:int = page.totals.used
	await click("ReleaseEntry")
	await click("ReleaseEntry")
	check(page.totals.used==before and not extra.state().previous,"release must only change index")
	var protected_bytes:int = page.totals.protected_bytes
	await click("ClearUnused")
	await click("ClearUnused")
	check(page.totals.used==protected_bytes and page.totals.reclaimable==0,"missed cleanup")
	check(page.store.verify().entries.all(func(e):return e.missing==0),"cleanup damaged other packs")
	await click("Back")
	check(game.menu.current==1 and ready("DriveOffline") and not ready("Rollback"),"wrong regional controls")
	print("Storage ",before," -> ",protected_bytes," bytes, failures ",failures)
	quit(int(failures>0))
