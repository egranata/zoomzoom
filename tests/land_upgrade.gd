extends SceneTree

const Job = preload("res://live/job.gd")
const Stream = preload("res://highway_stream.gd")
var failures := 0

func check(ok:bool,reason:String):
	if not ok:
		failures += 1
		printerr("FAIL ",reason)

func _initialize(): run.call_deferred()

func run():
	var home := OS.get_environment("XDG_DATA_HOME")
	if not home or not FileAccess.file_exists(home+"/upgrade-test"):
		printerr("Requires a disposable profile marked upgrade-test")
		quit(2)
		return
	var source := Stream.new()
	var count := 0
	for file in DirAccess.get_files_at(Job.ROOT):
		if not file.begins_with("world4_") or not file.ends_with(".json"): continue
		var key := Vector2i(int(file.split("_")[1]),int(file.split("_")[2]))
		var settings := {"version":"","online":false,"span":40075016.68557849/16384./cosh(PI*(1.-(2*key.y+1.)/16384.)),
			"photo":file.ends_with("_1.json"),"transfer":0,"memory":384*1048576}
		var job := Job.new()
		job.stream = source
		var old := job.acquire(key,settings)
		if old.has("error") or old.has("land_version"): continue
		var original := job.object
		settings.online = true
		settings.saved_tiles = {key:original}
		settings.saved_photo = settings.photo
		var pinned := job.acquire(key,settings)
		check(pinned==old and original==job.object,"pinned data changed")
		settings.erase("saved_tiles")
		var thread := Thread.new()
		thread.start(job.acquire.bind(key,settings))
		while thread.is_alive(): await process_frame
		var scene:Dictionary = thread.wait_to_finish()
		check(scene.get("land_version")==1 and job.object!=original,"upgrade failed "+file)
		check(job.hit and job.attempts==0 and job.used==0,"migration transfer")
		check(scene.roads==old.roads and scene.heights==old.heights and scene.inputs==old.inputs,"migration changed map")
		settings.online = false
		var cached := job.acquire(key,settings)
		check(cached==scene and job.attempts==0,"offline reload")
		print(key," fuel ",scene.get("fuel",[]).size()," aisles ",scene.get("aisles",[]).size()," streams ",scene.get("streams",[]).size())
		count += 1
	print("Upgraded ",count," failures ",failures)
	quit(int(failures>0 or count==0))
