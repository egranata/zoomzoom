extends SceneTree

const Stream = preload("res://highway_stream.gd")
const Job = preload("res://live/job.gd")
const KEY := Vector2i(2903,5981)
var config := {"online":false,"version":"","photo":true,"transfer":0,"memory":268435456,"span":1770.}
var stream
var failures := 0

func check(ok:bool,msg:String):
	if not ok:
		printerr("FAIL ",msg)
		failures += 1

func _initialize():
	# Refuse to corrupt any non-disposable directory.
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/review-m37-fixture"):
		quit(1)
		return
	stream = Stream.new()
	var mode := OS.get_cmdline_user_args()[-1]
	var initial = Job.new()
	initial.stream = stream
	if mode=="cold":
		config.online = true
		check(initial.acquire(KEY,config).has("error") and initial.attempts==0,"zero transfer")
		config.transfer = 8*1048576
	var result:Dictionary = initial.run(KEY,config,Vector2.ZERO)
	if result.has("error"):
		printerr("FAIL job ",result)
		quit(1)
		return
	print(mode," bytes ",initial.used," requests ",initial.attempts," acquisition ",result.source_ms,
		" ms build ",result.build_ms," ms year ",result.year," triangles ",result.counts)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(result.meshes.asphalt.get_faces().to_byte_array())
	var hash := digest.finish().hex_encode()
	var root_path:String = Job.ROOT
	var link := root_path+"world4_2903_5981_1.json"
	var marker := root_path+"checks.temporary"
	if mode=="cold":
		check(not initial.hit and initial.used>0 and initial.used<=config.transfer and initial.attempts>=3,"cold transfer")
		check(result.year>0 and result.counts.walls>0 and result.counts.asphalt>0,"Boise live coverage")
		FileAccess.open(marker,FileAccess.WRITE).store_string(hash)
	elif mode=="offline":
		check(initial.hit and initial.attempts==0 and initial.used==0,"offline attempted requests")
		check(hash==FileAccess.get_file_as_string(marker),"offline collision changed")
		var next := Job.new()
		next.stream = stream
		config.version = "future"
		check(next.acquire(KEY,config).has("error"),"mixed snapshot")
		config.version = ""
		check(next.acquire(KEY+Vector2i.RIGHT,config).has("error"),"unprepared area accepted")
		var spec:Dictionary = next.read(link)
		var malformed:Dictionary = spec.duplicate()
		malformed.size = "overwritten"
		FileAccess.open(link,FileAccess.WRITE).store_string(JSON.stringify(malformed))
		check(next.acquire(KEY,config).has("error"),"malformed index accepted")
		FileAccess.open(link,FileAccess.WRITE).store_string(JSON.stringify(spec))
		var raw:String = root_path+spec.sha+".bin"
		var f := FileAccess.open(raw,FileAccess.READ_WRITE)
		var byte := f.get_8()
		f.seek(0)
		f.store_8(byte^1)
		f.close()
		check(next.acquire(KEY,config).has("error") and next.attempts==0,"corrupt cache accepted or attempted network")
	else:
		check(false,"unknown mode")
	print("Cache failures ",failures)
	quit(int(failures>0))
