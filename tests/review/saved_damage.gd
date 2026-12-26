extends "m310_ui.gd"
const Source=preload("res://highway_stream.gd")
const Saved=preload("res://places/saved_trips.gd")

func run():
	if not Geo.offline() or not OS.get_environment("REVIEW_TMP"): quit(2); return
	var source=Source.new(false,true)
	var store=Saved.new(source)
	var data:=store.state()
	var key:String=data.saved.keys()[0]
	var trip:=store.reopen(key)
	var first:String=trip.bands.values()[0].sha
	var path:String=store.ROOT+first+".bin"
	var bytes:=FileAccess.get_file_as_bytes(path)
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(bytes.slice(0,bytes.size()-1))
	f.close()
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	menu=game.menu
	await click("SavedTrips")
	var panel=menu.planner
	panel.list.item_selected.emit(0)
	await click("Drive")
	check(not game.running and "damaged" in panel.note.text,"truncated regional band accepted")
	print("Truncation ",panel.note.text)
	bytes[0]^=1
	f=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	check(store.reopen(key).has("error"),"wrong band contents accepted")
	bytes[0]^=1
	f=FileAccess.open(path,FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	var partial:=data.duplicate(true)
	partial.saved[key].objects.erase(first)
	check(store._save(partial) and store.reopen(key).has("error"),"missing reference accepted")
	check(store._save(data) and not store.reopen(key).has("error"),"restored route unavailable")
	check(store.set_budget(67108864).ok,"budget restore")
	var previous=store.stream.offline
	store.stream.offline=false
	check(store.apply(store.plans()[0],67108864,67108864).ok,"local pin")
	check(store.apply(store.plans()[1],67108864,67108864).ok,"local pin update")
	store.stream.offline=previous
	check(store.rollback().ok and not store.reopen(key).has("error"),"rollback broke saved route")
	print("Maps after rollback ",store.state().current.seattle.title)
	check(store.remove(key) and store.state().saved.is_empty(),"remove failed")
	var pins:=store._pins(store.state())
	check(store.set_budget(store._size(pins)).ok,"could not trim")
	check(store.ready_start(store.state().current.seattle)>=0 and store.rollback().ok,"regional pins lost")
	print("Verified ",pins.size()," map objects after trip removal")
	quit(int(errors>0))
