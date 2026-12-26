extends SceneTree

# Build a shared-object graph independent of the regional geometry. The
# sentinels deliberately resemble occupied cache objects without being one.
const Store = preload("res://trip_store.gd")
const Source = preload("res://highway_stream.gd")
const Manager = preload("res://places/pack_store.gd")
var failures := 0
var source
var manager

func check(ok:bool,reason:String):
	if not ok:
		failures+=1
		printerr("FAIL ",reason)

func write(path:String,text:String):
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(text)
	file.close()

func object(text:String)->String:
	var key:=text.sha256_text()
	write(Store.ROOT+key+".bin",text)
	return key

func entry(data:Dictionary,slot:String):
	for row in data.entries:
		if row.slot==slot: return row
	check(false,"missing row "+slot)
	return {}

func hold(id:int,key:String,n:int):
	var spec:={"sha":key,"size":n}
	var link:=Store.ROOT+"active.json"
	write(link,JSON.stringify(spec))
	check(Store.reserve(id,spec,source,link),"reserve "+key)

func _initialize():
	var root_path:=OS.get_environment("XDG_DATA_HOME")
	if not root_path or not FileAccess.file_exists(root_path+"/pack43-fixture"):
		quit(2)
		return
	source=Source.new()
	manager=Manager.new(source,false)
	if not source.offline or manager._inventory() or FileAccess.file_exists(Store.INDEX):
		quit(2)
		return
	var index:Dictionary=manager.state()
	var a:=object("a".repeat(5))
	var b:=object("b".repeat(7))
	var c:=object("c".repeat(11))
	var d:=object("d".repeat(13))
	var e:=object("e".repeat(17))
	var f:=object("f".repeat(19))
	var sentinels:=["+"+"1".repeat(63)+".bin","-"+"1".repeat(63)+".bin","A".repeat(64)+".bin","unknown.bin",e+".bin.tmp"]
	for filename in sentinels: write(Store.ROOT+filename,"unknown")
	index.current.pack={"title":"same","catalog":"revision","objects":{a:5,b:7}}
	index.previous.pack={"title":"same","catalog":"revision","objects":{b:7,c:11}}
	index.saved[d]={"title":"same","catalog":"revision","objects":{c:11,d:13}}
	check(manager._save(index),"write index")
	hold(41,c,11)
	hold(42,f,19)
	var data:Dictionary=manager.inventory()
	check(data.ok and data.entries.size()==3,"three independent entries")
	print("Inventory ",data.used," protected ",data.protected_bytes," reclaimable ",data.reclaimable)
	check(data.used==72 and data.protected_bytes==55 and data.reclaimable==17,"shared inventory or non-object counted")
	var cur:Dictionary=entry(data,"current")
	var prev:Dictionary=entry(data,"previous")
	var saved:Dictionary=entry(data,"saved")
	check(cur.exclusive==5 and prev.exclusive==0 and saved.exclusive==13,"exclusive sizes")
	check(not manager.release_entry("current","pack",cur).ok,"current removal bypass")
	check(not manager.release_entry("previous","pack",cur).ok,"wrong selection accepted")
	check(not manager.release_entry("other","pack",prev).ok,"invalid slot")
	check(manager.clear_unused().ok and not FileAccess.file_exists(Store.ROOT+e+".bin"),"free object survived")
	for filename in sentinels:
		check(FileAccess.file_exists(Store.ROOT+filename),"unexpected removal "+filename)
	check(manager.clear_unused().ok,"second cleanup")
	for sha in [a,b,c,d,f]: check(FileAccess.get_sha256(Store.ROOT+sha+".bin")==sha,"protected file lost")
	write(Store.ROOT+b+".bin","X".repeat(7))
	var verified:Dictionary=manager.verify()
	check(entry(verified,"current").missing==1 and entry(verified,"previous").missing==1 and entry(verified,"saved").missing==0,"same-length corruption should propagate to both references")
	object("b".repeat(7))
	var replacement:=object("x".repeat(11))
	index.previous.pack.objects={b:7,replacement:11}
	hold(43,replacement,11)
	check(manager._save(index),"replace previous")
	check(not manager.release_entry("previous","pack",prev).ok,"stale title, revision and size matched different objects")
	check(manager.state().previous.has("pack"),"stale request deleted new entry")
	check(manager.release_entry("previous","pack",entry(manager.inventory(),"previous")).ok,"release previous")
	var obstruction:=ProjectSettings.globalize_path(Store.INDEX+"."+str(OS.get_process_id())+".tmp")
	check(DirAccess.make_dir_absolute(obstruction)==OK,"stage obstruction")
	check(not manager.release_entry("saved",d,entry(manager.inventory(),"saved")).ok,"failed write reported success")
	check(manager.state().saved.has(d),"lost reservation after failed write")
	check(DirAccess.remove_absolute(obstruction)==OK,"restore stage")
	check(manager.release_entry("saved",d,entry(manager.inventory(),"saved")).ok,"release saved")
	check(manager.clear_unused().ok,"clear after release")
	check(manager.inventory().used==53,"active reservations lost")
	for id in [41,42,43]: Store.release(id)
	check(manager.clear_unused().ok and manager.inventory().used==12,"reserved objects did not become reclaimable")
	var unknown:=object("unprotected")
	write(Store.INDEX,"partial")
	check(not manager.inventory().ok and not manager.clear_unused().ok and not manager.verify().ok,"malformed index accepted")
	check(not manager.release_entry("saved",d,saved).ok and FileAccess.file_exists(Store.ROOT+unknown+".bin"),"destructive action on invalid index")
	check(source.attempts==0,"network request")
	print("Storage audit failures ",failures)
	quit(int(failures>0))
