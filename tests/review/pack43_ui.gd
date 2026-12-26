extends "m310_ui.gd"

const Source = preload("res://highway_stream.gd")
const Store = preload("res://trip_store.gd")
var panel
var store

func choose(slot:String):
	var i:int=panel.entries.find_custom(func(e): return e.slot==slot)
	check(i>=0,"no "+slot+" row")
	if i<0: return
	var box:Rect2=panel.list.get_item_rect(i)
	var pixel:Vector2=panel.list.get_global_transform_with_canvas()*box.get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=pixel
	root.push_input(motion,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=pixel
		event.button_index=MOUSE_BUTTON_LEFT
		event.pressed=down
		root.push_input(event,true)
	for j in 2: await process_frame
	check(panel.list.is_selected(i),"mouse failed on "+slot)

func verify_all():
	await click("Verify")
	while panel.job: await process_frame

func open_storage():
	await click("Storage")
	panel=menu.planner
	check(panel and panel.get("entries")!=null,"no storage page")

func run():
	if not Geo.offline() or not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/pack43-fixture"):
		quit(2)
		return
	var source=Source.new(true)
	if source.origin_port or FileAccess.file_exists(Store.INDEX): quit(2);return
	# Prepare two regional snapshots from the shipped files only.
	source.offline=false
	store=Store.new(source)
	for i in [0,1]:
		var result:Dictionary=store.apply(store.options[i],Store.DEFAULT_DISK,Store.DEFAULT_DISK)
		check(result.ok and not result.attempts,"Elko fixture "+result.message)
	source.offline=true
	var state:Dictionary=store.state()
	var saved:="saved snapshot".sha256_text()
	var file:=Store.ROOT+saved+".bin"
	var bytes:="saved snapshot".to_utf8_buffer()
	check(source.write_verified(file,bytes,{"sha":saved,"size":bytes.size()}),"write saved fixture")
	state.saved[saved]={"objects":{saved:bytes.size()},"title":"1 First Street  →  Downtown","catalog":"1"}
	check(store._save(state),"save metadata")
	var stray:="unneeded".sha256_text()
	var path:=Store.ROOT+stray+".bin"
	check(source.write_verified(path,"unneeded".to_utf8_buffer(),{"sha":stray,"size":8}),"write unused fixture")
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 4: await process_frame
	menu=game.menu
	await click("Offline")
	await open_storage()
	if errors: quit(1);return
	# Hold the shared writer long enough to exercise Back during hashing.
	Store.writer.lock()
	await click("Verify")
	check(panel.job!=null and panel.actions.ClearUnused.disabled,"verification did not interlock")
	await key(KEY_ESCAPE)
	check(menu.planner==panel,"left before verification finished")
	Store.writer.unlock()
	var until:=Time.get_ticks_msec()+10000
	while menu.planner==panel and Time.get_ticks_msec()<until: await process_frame
	check(menu.planner!=panel and menu.current==1,"did not return to Seattle after verification")
	if errors: quit(1); return
	await open_storage()
	check(panel.entries.size()==3,"expected one current, one previous, one saved")
	await choose("previous")
	await click("ReleaseEntry")
	await choose("saved")
	await click("ReleaseEntry")
	check(store.state().saved.size()==1 and store.state().previous.size()==1,"confirmation carried to different entry")
	await key(KEY_ESCAPE)
	check(menu.planner==panel,"Escape left panel during confirmation")
	if errors: quit(1);return
	await click("ClearUnused")
	check(FileAccess.file_exists(path),"cleared on first click")
	await key(KEY_ESCAPE)
	await click("ClearUnused")
	check(FileAccess.file_exists(path),"cleared after cancelling confirmation")
	# Change the set but not the byte total between clicks.
	DirAccess.remove_absolute(path)
	var newer:="newcache".sha256_text()
	path=Store.ROOT+newer+".bin"
	check(source.write_verified(path,"newcache".to_utf8_buffer(),{"sha":newer,"size":8}),"second unused object")
	await click("ClearUnused")
	print("Changed unused set ",panel.notice.text)
	check(FileAccess.file_exists(path),"cleanup deleted a different object under stale confirmation")
	await click("ClearUnused")
	check(FileAccess.file_exists(path),"cleanup retry skipped confirmation")
	await click("ClearUnused")
	check(not FileAccess.file_exists(path),"failed to clear unused file")
	check(not store.state().previous.is_empty() and store.ready_start(store.state().current.elko)>=0,"cleanup damaged Elko")
	var corrupt:=bytes.duplicate()
	corrupt[0]+=1
	FileAccess.open(file,FileAccess.WRITE).store_buffer(corrupt)
	await verify_all()
	var bad:=0
	for row in panel.entries: bad+=int(row.missing)
	print("Verified with damage ",bad," ",panel.notice.text)
	check(bad==1,"hash failure absent")
	await choose("saved")
	await click("ReleaseEntry")
	await click("ReleaseEntry")
	check(store.state().saved.is_empty() and panel.entries.size()==2,"saved removal")
	await choose("previous")
	await click("ReleaseEntry")
	await click("ReleaseEntry")
	check(store.state().previous.is_empty() and panel.entries.size()==1,"previous release")
	await choose("current")
	await click("ManageRegion")
	check(menu.current==2 and menu.planner.store.region=="elko","wrong region")
	check(not menu.planner.actions.DriveOffline.disabled and menu.planner.actions.Rollback.disabled,"current or previous status")
	await open_storage()
	await click("Back")
	check(menu.current==2 and menu.planner.store.region=="elko","lost prior region")
	# Damaged metadata must close destructive paths; restore the fixture.
	var intact:Dictionary=store.state()
	FileAccess.open(Store.INDEX,FileAccess.WRITE).store_string("broken")
	await open_storage()
	check(panel.actions.Verify.disabled and panel.actions.ClearUnused.disabled and not panel.actions.ReleaseEntry.visible,"damaged index permitted cleanup")
	check(store._save(intact),"restore index")
	await click("Back")
	await click("DriveOffline")
	for i in 80: await physics_frame
	check(game.running and not paused and game.district.stream.pinned_only and game.car.surface=="asphalt","offline launch")
	check(not source.attempts and not game.district.stream.attempts,"network")
	print("UI audit failures ",errors)
	quit(int(errors>0))
