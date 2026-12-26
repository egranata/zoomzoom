extends SceneTree

const Job = preload("res://live/job.gd")
const Stream = preload("res://highway_stream.gd")
var failures := 0

func check(ok:bool,why:String):
	if not ok:
		printerr("FAIL ",why)
		failures+=1

func digest(tile:Dictionary) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var keys := (tile.meshes as Dictionary).keys()
	keys.sort()
	for key in keys:
		ctx.update(key.to_utf8_buffer())
		var arrays:Array = tile.meshes[key].surface_get_arrays(0)
		ctx.update(arrays[Mesh.ARRAY_VERTEX].to_byte_array())
		ctx.update(arrays[Mesh.ARRAY_COLOR].to_byte_array())
		if tile.shapes.has(key): ctx.update(tile.shapes[key].get_faces().to_byte_array())
	return ctx.finish().hex_encode()

func _initialize():
	var source := Stream.new()
	if not source.offline or not OS.get_environment("XDG_DATA_HOME"): quit(2);return
	var upgrade := OS.get_environment("REVIEW_UPGRADE")=="1"
	var fuel := 0
	var streams := 0
	var aisles := 0
	var runs := 0
	var total := 0
	var largest := 0
	for file in DirAccess.get_files_at(Job.ROOT):
		if not file.begins_with("world4_") or not file.ends_with(".json"): continue
		var key := Vector2i(int(file.split("_")[1]),int(file.split("_")[2]))
		var span := 40075016.68557849/16384./cosh(PI*(1.-(2*key.y+1.)/16384.))
		var photo := file.ends_with("_1.json")
		var settings := {"version":"","span":span,"photo":photo,"memory":384*1048576,"online":upgrade,"transfer":0}
		var initial:Dictionary = Job.new().read(Job.ROOT+file)
		var hash1 := ""
		for i in 2:
			var job = Job.new()
			job.stream = source
			var thread := Thread.new()
			thread.start(job.run.bind(key,settings,Vector2.ZERO))
			var tile:Dictionary = thread.wait_to_finish()
			check(not tile.has("error") and job.hit and not job.attempts and not job.used,"cache "+file+str(tile.get("error")))
			if tile.has("error"): continue
			preload("res://live/mesh.gd").publish(tile)
			var h := digest(tile)
			if i==0: hash1=h
			else: check(h==hash1,"nondeterministic "+file)
			runs+=1
			total+=tile.build_ms
			largest=maxi(largest,tile.cost)
			print(file," ",tile.build_ms," ms ",tile.cost," bytes ",tile.counts," ",h.left(12))
		var job = Job.new()
		job.stream = source
		var fixed := settings.duplicate()
		fixed.saved_tiles={key:initial}
		fixed.saved_photo=photo
		var old = job.acquire(key,fixed)
		check(not old.has("error") and job.object.sha==initial.sha and not old.has("land_version"),"legacy pin "+file)
		settings.online=false
		var scene = job.acquire(key,settings)
		check((scene.get("land_version")==1)==upgrade and (job.object.sha!=initial.sha)==upgrade,"upgrade "+file)
		check(old.get("roads")==scene.get("roads"),"changed road graph "+file)
		fuel+=scene.get("fuel",[]).size()
		streams+=scene.get("streams",[]).size()
		aisles+=scene.get("aisles",[]).size()
	print("fuel ",fuel," streams ",streams," aisles ",aisles)
	check(runs>0 and source.attempts==0,"empty source or network")
	print("Legacy builds ",runs," total ms ",total," peak cost ",largest," failures ",failures)
	quit(int(failures>0))
