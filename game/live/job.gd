extends RefCounted

const ROOT := "user://m3/"
const Store = preload("res://trip_store.gd")
var stream
var lock := Mutex.new()
var cancelled := false
var used := 0
var attempts := 0
var hit := false
var object := {}
var folder: String

func cancel():
	lock.lock()
	cancelled = true
	lock.unlock()

func stopped() -> bool:
	lock.lock()
	var value := cancelled
	lock.unlock()
	return value

func read(path:String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

func collect(key:Vector2i,settings:Dictionary,legacy:Dictionary={}) -> Dictionary:
	var script := ProjectSettings.globalize_path("res://live/source.py") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()+"/source.py"
	if legacy:
		var scene_file := FileAccess.open(folder+"legacy.json",FileAccess.WRITE)
		if not scene_file: return {"error":"Cannot stage cached scenery"}
		scene_file.store_string(JSON.stringify(legacy.scene,"",false,true))
		scene_file.close()
		var vector_file := FileAccess.open(folder+"vectors",FileAccess.WRITE)
		if not vector_file: return {"error":"Cannot stage cached vectors"}
		vector_file.store_buffer(legacy.raw.vectors)
		vector_file.close()
	var args := ["-I",script,ProjectSettings.globalize_path(folder),str(key.x),str(key.y),str(int(settings.photo)),settings.version,str(settings.transfer),str(settings.memory)]
	var pid := OS.create_process("python3",args)
	if pid<0: return {"error":"Install Python 3 and Pillow"}
	var begin := Time.get_ticks_msec()
	while OS.is_process_running(pid):
		if stopped() or Time.get_ticks_msec()-begin>60000:
			OS.kill(pid)
			break
		OS.delay_msec(25)
	var status := read(folder+"status")
	if status.is_empty():
		if FileAccess.file_exists(folder+"attempts"): attempts = FileAccess.get_file_as_string(folder+"attempts").to_int()
		# A killed request may still have been in flight. Reserve its remaining
		# allowance rather than permitting repeated cancellations to bypass it.
		used = settings.transfer if not stopped() else mini(settings.transfer,FileAccess.get_file_as_string(folder+"usage").to_int()+65536) if FileAccess.file_exists(folder+"usage") else mini(settings.transfer,65536)
		return {"error":"Source timeout or missing Python 3 / Pillow"}
	used = int(status.used)
	attempts = int(status.attempts)
	if status.has("error"): return status
	var scene := read(folder+"scene")
	if scene.is_empty(): return {"error":"Invalid source result"}
	if legacy:
		if scene.get("land_version")!=1 or scene.get("underpass_version")!=1: return {"error":"No updated scenery"}
		return {"scene":scene,"raw":legacy.raw}
	var raw := {}
	for item in scene.inputs:
		var file:String = folder+item.name
		if item.name.get_file()!=item.name or FileAccess.get_sha256(file)!=item.sha: return {"error":"Input verification failed"}
		raw[item.name] = FileAccess.get_file_as_bytes(file)
	return {"scene":scene,"raw":raw}

func acquire(key:Vector2i,settings:Dictionary) -> Dictionary:
	var link := ROOT+"world4_%d_%d_%d.json"%[key.x,key.y,int(settings.photo)]
	var fixed:Dictionary = settings.get("saved_tiles",{}) if settings.get("saved_photo")==settings.photo else {}
	var index:Dictionary = fixed[key] if fixed.has(key) else read(link)
	var store = Store.new(stream,false)
	if index.get("sha") is String and store._digest(index.sha) and typeof(index.get("size")) in [TYPE_INT,TYPE_FLOAT] and index.size>0 and index.size<=settings.memory:
		var bytes:PackedByteArray = stream.verified(ROOT+index.sha+".bin",index)
		if not bytes.is_empty():
			var payload = bytes_to_var(bytes.decompress_dynamic(32000000,FileAccess.COMPRESSION_GZIP))
			if payload is Dictionary and payload.get("scene") is Dictionary:
				var cached:Dictionary = payload.scene
				var year := int(cached.get("year",-1))
				var current := int(Time.get_date_dict_from_system().year)
				var recent := year==0 or (year<=current and year>=current-4)
				if recent and (not settings.version or settings.version==cached.get("version")) and cached.get("x")==key.x and cached.get("y")==key.y:
					object = index
					hit = true
					# Upgrade from verified bytes only when the importer is enabled.
					# Offline playback and saved drives keep their exact source object.
					if settings.online and not fixed.has(key) and cached.get("underpass_version")!=1 and payload.get("raw",{}).has("vectors"):
						return upgrade(key,settings,link,payload)
					return cached
	if not settings.online: return {"error":"Outside cached coverage"}
	if settings.transfer<1: return {"error":"Transfer limit reached"}
	return import_tile(key,settings,link)

func upgrade(key:Vector2i,settings:Dictionary,link:String,legacy:Dictionary) -> Dictionary:
	# Keep the fallback alive even if staging a second copy exceeds the limit.
	var owner := get_instance_id()
	if not Store.reserve(owner,object,stream,link): return legacy.scene
	var local := settings.duplicate()
	local.transfer = 0
	local.version = legacy.scene.version
	var result := import_tile(key,local,link,legacy)
	Store.release(owner)
	return legacy.scene if result.has("error") else result

func import_tile(key:Vector2i,settings:Dictionary,link:String,legacy:Dictionary={}) -> Dictionary:
	var store = Store.new(stream,false)
	folder = ROOT+"job_%s_%s/"%[OS.get_process_id(),get_instance_id()]
	if DirAccess.make_dir_recursive_absolute(folder)!=OK: return {"error":"Cache unavailable"}
	var bundle := collect(key,settings,legacy)
	for file in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder+file)
	DirAccess.remove_absolute(folder)
	if bundle.has("error") or stopped(): return {"error":bundle.get("error","Cancelled")}
	var plain := var_to_bytes(bundle)
	if plain.size()>32000000: return {"error":"Oversize tile"}
	var packed := plain.compress(FileAccess.COMPRESSION_GZIP)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(packed)
	var sha := ctx.finish().hex_encode()
	var spec := {"sha":sha,"size":packed.size()}
	if not store.persist(ROOT+sha+".bin",packed,spec):
		return {"error":"Need %d bytes plus pins. Increase disk limit."%packed.size()}
	var text := JSON.stringify(spec)
	var buf := text.to_utf8_buffer()
	if not stream.write_verified(link,buf,{"size":buf.size(),"sha":text.sha256_text()}): return {"error":"Cache index write failed"}
	object = spec
	return bundle.scene

func run(key:Vector2i,settings:Dictionary,base:Vector2) -> Dictionary:
	var start := Time.get_ticks_msec()
	var scene := acquire(key,settings)
	if scene.has("error"): return scene
	if scene.x!=key.x or scene.y!=key.y or (settings.version and settings.version!=scene.version):
		return {"error":"Tile revision mismatch"}
	if stopped(): return {"error":"Cancelled"}
	var acquired := Time.get_ticks_msec()
	var builder = preload("res://live/mesh.gd").new()
	builder.clustered = true
	builder.chart = settings.get("chart")
	var tile:Dictionary = builder.build(scene,settings.span,base,settings.memory)
	if tile.has("error"): return tile
	builder.layers.clear()
	builder.roads = []
	tile.surface = builder
	tile.year = scene.year
	tile.fallback = scene.fallback
	tile.version = scene.version
	tile.source_ms = acquired-start
	tile.build_ms = Time.get_ticks_msec()-acquired
	tile.hits = int(hit)
	return tile
