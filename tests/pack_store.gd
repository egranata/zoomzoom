extends SceneTree

# XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --script "$PWD/tests/pack_store.gd" -- --offline-cache
const Stream = preload("res://highway_stream.gd")
const Pack = preload("res://places/pack_store.gd")
const Saved = preload("res://places/saved_trips.gd")
var failures := 0

func check(ok:bool,reason:String):
	if not ok:
		printerr("FAIL ",reason)
		failures += 1

func fixture(text:String) -> Dictionary:
	var spec := {"sha":text.sha256_text(),"size":text.length()}
	write(Pack.ROOT+spec.sha+".bin",text)
	return spec

func write(path:String,text:String):
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(text)
	file.close()

func region_entry(specs:Array) -> Dictionary:
	var entry := {"catalog":"regional","base":"map","title":"Test trip","start":0,"objects":{},"bands":{}}
	for spec in specs:
		entry.objects[spec.sha] = spec.size
		entry.bands[str(entry.bands.size())] = spec
	return entry

func _initialize():
	var source = Stream.new()
	var store = Pack.new(source,false)
	if not OS.get_environment("XDG_DATA_HOME") or not source.offline or DirAccess.get_files_at(Pack.ROOT):
		printerr("Requires empty disposable XDG_DATA_HOME with --offline-cache")
		quit(2)
		return
	var common := fixture("shared")
	var old := fixture("old")
	var held := fixture("reserved")
	fixture("orphan")
	var link := Pack.ROOT+"test-link.json"
	write(link,JSON.stringify(held))
	var owner := get_instance_id()
	check(Pack.reserve(owner,held,source,link),"cannot reserve")
	var data:Dictionary = store.state()
	data.current.pack = region_entry([common,held])
	data.previous.pack = region_entry([common,old])
	data.erase("saved")
	check(store._save(data),"legacy index")
	var summary := store.inventory()
	check(summary.ok and summary.entries.size()==2 and summary.used==23 and summary.reclaimable==6,"legacy totals")
	check(summary.entries[0].exclusive==0 and summary.entries[1].exclusive==3,"reservation or shared accounting")
	var saved = Saved.new(source,false)
	var start := Vector2(100,200)
	var trip := {"format":1,"host":300,"tiles":{Vector2i.ZERO:common},"bands":{},
		"origin":{"label":"From"},"destination":{"label":"To"},
		"route":{"points":PackedVector2Array([start,start+Vector2.UP]),"length":1.},
		"start":Transform3D.IDENTITY}
	check(saved._publish(trip).ok,"saved snapshot")
	summary = store.verify()
	var row:Dictionary = summary.entries[2]
	check(row.size==row.exclusive+6 and summary.protected_bytes==17+row.exclusive,"saved shared bytes")
	check(not store.release_entry("current","pack",summary.entries[0]).ok,"current bypass")
	check(not store.release_entry("previous","pack",row).ok,"wrong selection")
	var previous:Dictionary = summary.entries[1]
	data = store.state()
	data.previous.pack.catalog = "updated"
	check(store._save(data) and not store.release_entry("previous","pack",previous).ok,"stale selection")
	var path:String = Pack.ROOT+common.sha+".bin"
	write(path,"broken")
	check(store.inventory().entries[0].missing==0,"size-only check")
	var worker := Thread.new()
	worker.start(store.verify)
	summary = worker.wait_to_finish()
	for entry in summary.entries: check(entry.missing==1,"same-size corruption")
	write(path,"bad")
	summary = store.inventory()
	check(summary.entries[0].missing==1 and summary.used==20+row.exclusive,"truncated bytes")
	write(path,"shared")
	var unknown := [Pack.ROOT+"other.bin",Pack.ROOT+"+"+"a".repeat(63)+".bin",Pack.ROOT+"wrong.tmp"]
	for file in unknown: write(file,"keep")
	check(store.release_entry("previous","pack",summary.entries[1]).ok,"release previous")
	check(not store.clear_unused(summary.cleanup_revision).ok and store.inventory().reclaimable==9,"stale cleanup approval")
	var before:Dictionary = store.inventory()
	DirAccess.remove_absolute(Pack.ROOT+"orphan".sha256_text()+".bin")
	fixture("unused")
	check(not store.clear_unused(before.cleanup_revision).ok,"different files with the same total")
	check(store.clear_unused(store.inventory().cleanup_revision).bytes==9,"discard only prior and unused")
	check(store.release_entry("saved",row.key,row).ok,"release saved")
	check(store.clear_unused().bytes==row.exclusive and store.clear_unused().bytes==0,"remove once")
	check(store.unpin().ok and store.clear_unused().bytes==6,"retain live bytes")
	Pack.release(owner)
	check(store.inventory().reclaimable==8,"released reservation")
	write(Pack.INDEX,"corrupt")
	check(not store.inventory().ok and not store.clear_unused().ok and FileAccess.file_exists(Pack.ROOT+held.sha+".bin"),"invalid index protection")
	for file in unknown+[link]: check(FileAccess.file_exists(file),"unowned file removed")
	check(source.attempts==0,"network access")
	print("Pack store failures ",failures)
	quit(int(failures>0))
