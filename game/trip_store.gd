extends RefCounted

# One writer across preparation and all of the stream's independent band workers.
# The only mutable publication is an index of content-addressed objects.
const ROOT := "user://m3/"
const INDEX := ROOT+"trips.json"
const MIB := 1048576
const DEFAULT_DISK := 64*MIB
static var writer := Mutex.new()
# Transient reservations cover both the current drive and a replacement
# preview. The disk files remain regular cache entries after release.
static var reservations := {}

static func release(owner_id:int):
	writer.lock()
	reservations.erase(owner_id)
	writer.unlock()

static func reserve(owner_id:int,spec:Dictionary,cache,link:String) -> bool:
	writer.lock()
	var index = JSON.parse_string(FileAccess.get_file_as_string(link)) if FileAccess.file_exists(link) else null
	if (not index is Dictionary or not index.get("sha") is String
			or typeof(index.get("size")) not in [TYPE_INT,TYPE_FLOAT]
			or index.sha!=spec.sha or index.size!=spec.size
			or cache.verified(ROOT+spec.sha+".bin",spec).is_empty()):
		writer.unlock()
		return false
	if not reservations.has(owner_id): reservations[owner_id] = {}
	reservations[owner_id][spec.sha] = spec.size
	writer.unlock()
	return true

var stream
var region: String
var catalog_sha: String
var base_sha: String
var options: Array = []
var lock := Mutex.new()
var cancelled := false
var completed := 0

func _init(source, planning := true):
	stream = source
	region = "seattle" if source.city else ("elko" if source.grid else "pack")
	if not planning or stream.manifest.bands.is_empty(): return
	catalog_sha = FileAccess.get_file_as_string(source.source_root+"catalog.sha256")
	# Only band contents may change between compatible revisions. Include
	# origins, terrain, base city, spawn order and cell ownership in the guard.
	var base: Dictionary = source.manifest.duplicate()
	base.erase("bands")
	if not source.grid:
		base.terrain = preload("res://terrain_grid.gd").EXPECTED
		base.city = FileAccess.get_sha256("res://city.json")
	base_sha = JSON.stringify(base).sha256_text()
	if source.city:
		_route("Westlake and Denny loop",200,[[-188,326],[-189,496],[-175,580],[-80,647],[-85,260]])
		_route("Mercer and both I-5 ramps",204,[[-36,-173],[200,-185],[490,-260],[620,-780],[540,440]])
		_route("Fifth Avenue to Yesler",205,[[-878,17],[-873,492],[-110,1148],[627,2367]])
		_route("Alaskan Way and Pier 57",206,[[-400,1743],[-308,1886],[-137,2169],[-25,2370]])
		_route("I-90 floating bridge",203,[[4985,3666],[3585,3624]])
		_areas(["South Lake Union","Lakefront","Downtown","Lake Washington","Mercer","Space Needle","Great Wheel"],200)
	elif source.grid:
		_route("I-80 to Elburz and back",100,[[-19060,13175],[-15700,10540],[-14707,8507],
			[-12913,7126],[-8776,5224],[-5101,2562],[-1902,-413],[-1,-1510],
			[1829,-2746],[4282,-6498],[6981,-10122],[10748,-12686],[12953,-12977],[18800,-13052]])
		_areas(["Elko west","Elko east","East hills","Downtown Elko"],100)
	else:
		# Montana bands span the whole width of each US 93 strip. The city
		# itself is part of the game installation and requires no cache.
		_route("Missoula to Hamilton",12,[[-3048,11800],[-8913,66000]])
		_route("Missoula to Polson",14,[[-4415,-11230],[-8493,-96000]])
		_route("Brooks through Lolo",1,[[0,0],[-3257,10099],[-3048,12150]])
		_areas(["South of Lolo","Hamilton","West of Missoula","Polson"],12)
	_add("Entire regional catalog","Area",200 if source.city else (100 if source.grid else 12),source.manifest.bands.keys())

func _add(title: String, kind: String, start: int, ids: Array):
	if ids.is_empty(): return
	ids.sort()
	options.append({"title":title,"type":kind,"start":start,"ids":ids})

func _areas(names: Array, first: int):
	for i in names.size():
		_route(names[i]+"  ·  3 km radius",first+i,[stream.manifest.spawns[i].point],3000.)

func _route(title: String, start: int, points: Array, radius := 0.):
	_add(title,"Area" if radius else "Route",start,band_ids(points,radius))

func band_ids(points: Array, radius := 0.) -> Array:
	# Conservative boxes cover every point along each leg, plus the complete
	# live prefetch radius and one kilometre for exits and changes of lane.
	var margin: float = stream.prefetch_distance()+(radius if radius else 1000.)
	var ids := {}
	for i in points.size():
		var a := Vector2(points[maxi(0,i-1)][0],points[maxi(0,i-1)][1])
		var b := Vector2(points[i][0],points[i][1])
		var corridor := Rect2(a,b-a).abs().grow(margin)
		for id in stream.manifest.bands:
			if stream.grid:
				if corridor.intersects(stream.boxes[id],true): ids[id] = true
			else:
				var z: float = int(id)*stream.manifest.span
				if z<=corridor.end.y and z+stream.manifest.span>=corridor.position.y: ids[id] = true
	return ids.keys()

func plans() -> Array:
	return options.duplicate(true)

func state() -> Dictionary:
	if not FileAccess.file_exists(INDEX):
		if DirAccess.dir_exists_absolute(INDEX): return {}
		return {"disk":DEFAULT_DISK,"current":{},"previous":{},"saved":{}}
	var content := FileAccess.get_file_as_string(INDEX)
	if content.length()<66 or content.left(64)!=content.substr(65).sha256_text(): return {}
	var data = JSON.parse_string(content.substr(65))
	if not data is Dictionary or typeof(data.get("disk")) not in [TYPE_INT,TYPE_FLOAT] or data.disk<=0: return {}
	if not data.has("saved"): data.saved = {}
	for slot in ["current","previous","saved"]:
		if not data.get(slot) is Dictionary: return {}
		for key in data[slot]:
			var entry = data[slot][key]
			if not entry is Dictionary or not entry.get("objects") is Dictionary: return {}
			if not entry.get("title") is String or not entry.get("catalog") is String: return {}
			if slot=="saved" and (not _digest(key) or not entry.objects.has(key)): return {}
			for sha in entry.objects:
				if not _digest(sha) or typeof(entry.objects[sha]) not in [TYPE_FLOAT,TYPE_INT] or int(entry.objects[sha])<=0: return {}
	return data

# Restrict playback to a complete snapshot. Never substitute current
# release data when an older pinned band's bytes are absent or damaged.
func compatible(entry: Dictionary) -> bool:
	if entry.get("base","")!=base_sha or not entry.get("bands") is Dictionary: return false
	for plan in options:
		if plan.title!=entry.title or plan.start!=entry.get("start"): continue
		if plan.ids.size()!=entry.bands.size(): return false
		for id in plan.ids:
			var spec = entry.bands.get(id)
			if not spec is Dictionary or not spec.get("sha") is String: return false
			if not entry.objects.has(spec.sha) or spec.get("size")!=entry.objects[spec.sha]: return false
			if spec.has("raw_size") and (typeof(spec.raw_size) not in [TYPE_FLOAT,TYPE_INT] or spec.raw_size<1 or spec.raw_size>67108864): return false
		return true
	return false

func ready_start(entry: Dictionary) -> int:
	if not compatible(entry): return -1
	for spec in entry.bands.values():
		if stream.verified(ROOT+spec.sha+".bin",spec).is_empty(): return -1
	return int(entry.start)

func _digest(sha: String) -> bool:
	return sha.length()==64 and sha[0] not in ["+","-"] and sha.to_lower()==sha and sha.is_valid_hex_number(false)

func _save(data: Dictionary) -> bool:
	var json := JSON.stringify(data)
	var payload := (json.sha256_text()+"\n"+json).to_utf8_buffer()
	return stream.write_verified(INDEX,payload,{"size":payload.size(),"sha":payload.get_string_from_utf8().sha256_text()})

func _pins(data: Dictionary) -> Dictionary:
	var pins := {}
	for slot in ["current","previous","saved"]:
		for entry in data[slot].values(): pins.merge(entry.objects)
	return pins

func _size(objects: Dictionary) -> int:
	var size := 0
	for length in objects.values(): size += int(length)
	return size

func _inventory() -> Dictionary:
	var objects := {}
	for file in DirAccess.get_files_at(ROOT):
		if not file.ends_with(".bin") or not _digest(file.get_basename()): continue
		var f := FileAccess.open(ROOT+file,FileAccess.READ)
		if f: objects[file.get_basename()] = f.get_length()
	return objects

# Never evict a pin, including the version needed for rollback. Unknown files
# in the user directory are outside this cache's ownership.
func _fit(data: Dictionary, incoming: Dictionary) -> bool:
	var keep := _pins(data)
	for held in reservations.values(): keep.merge(held)
	keep.merge(incoming,true)
	var objects := _inventory()
	var candidates := []
	for sha in objects:
		if not keep.has(sha): candidates.append(sha)
	objects.merge(keep,true)
	var excess := _size(objects)-int(data.disk)
	if excess<=0: return true
	if _size(keep)>data.disk: return false
	var times := {}
	for sha in candidates: times[sha] = FileAccess.get_modified_time(ROOT+sha+".bin")
	candidates.sort_custom(func(a,b): return times[a]<times[b] if times[a]!=times[b] else a<b)
	for sha in candidates:
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(ROOT+sha+".bin"))!=OK: return false
		excess -= int(objects[sha])
		if excess<=0: return true
	return false

func persist(path: String, bytes: PackedByteArray, spec: Dictionary) -> bool:
	writer.lock()
	var data := state()
	var ok: bool = not data.is_empty() and _fit(data,{spec.sha:spec.size}) and stream.write_verified(path,bytes,spec)
	writer.unlock()
	return ok

func _result(ok: bool, message: String, bytes := 0, attempts := 0) -> Dictionary:
	return {"ok":ok,"message":message,"bytes":bytes,"attempts":attempts}

func preview(plan: Dictionary) -> Dictionary:
	if plan not in options: return _result(false,"Unknown or outdated trip.")
	var objects := {}
	var missing := 0
	var cells := 0
	for id in plan.ids:
		var spec: Dictionary = stream.manifest.bands[id]
		if objects.has(spec.sha): continue
		objects[spec.sha] = int(spec.size)
		if stream.verified(ROOT+spec.sha+".bin",spec).is_empty(): missing += int(spec.size)
	for id in stream.required.values():
		if id in plan.ids: cells += 1
	return {"ok":true,"total":_size(objects),"missing":missing,"count":plan.ids.size(),
		"cells":cells,"objects":objects,"used":_size(_inventory())}

func cancel():
	lock.lock()
	cancelled = true
	lock.unlock()

func progress() -> int:
	lock.lock()
	var value := completed
	lock.unlock()
	return value

func _step(n: int) -> bool:
	lock.lock()
	completed = n
	var stop := cancelled
	lock.unlock()
	return not stop

func apply(plan: Dictionary, disk_bytes: int, transfer_bytes: int, refresh := false) -> Dictionary:
	writer.lock()
	var result := _prepare(plan,disk_bytes,transfer_bytes,refresh)
	writer.unlock()
	return result

func _prepare(plan: Dictionary, disk: int, transfer: int, refresh: bool) -> Dictionary:
	var data := state()
	if data.is_empty(): return _result(false,"Unreadable trip index. No changes made.")
	if disk<=0 or transfer<0: return _result(false,"Enter a positive disk limit and a nonnegative transfer limit.")
	var info := preview(plan)
	if not info.ok: return info
	var needed: int = info.total if refresh else info.missing
	if needed>transfer: return _result(false,"Transfer limit exceeded. Increase it or choose less coverage.")
	if stream.offline and needed: return _result(false,"Offline. Reconnect to prepare missing or refreshed data.")
	var keep := _pins(data)
	for held in reservations.values(): keep.merge(held)
	keep.merge(info.objects)
	if _size(keep)>disk: return _result(false,"Need %d bytes including existing pins. Increase disk or release a trip."%_size(keep))
	# Verify the whole batch before evicting anything. The largest shipped
	# region is under 30 MiB compressed. Publish the index only after reread.
	var pending := {}
	var attempts := 0
	var bytes := 0
	var n := 0
	for id in plan.ids:
		if not _step(n): return _result(false,"Cancelled. Previous trip retained.",bytes,attempts)
		var spec: Dictionary = stream.manifest.bands[id]
		var path: String = ROOT+spec.sha+".bin"
		if not pending.has(spec.sha) and (refresh or stream.verified(path,spec).is_empty()):
			if bytes+int(spec.size)>transfer or stream.offline:
				return _result(false,"Coverage changed. Check the estimate again.",bytes,attempts)
			attempts += int(stream.origin_port!=0)
			var chunk: PackedByteArray = stream.download(id,spec) if stream.origin_port else stream.verified(stream.source_root+id+".bin",spec)
			if chunk.is_empty(): return _result(false,"Could not verify chunk "+id+". Previous trip retained.",bytes,attempts)
			pending[spec.sha] = chunk
			bytes += chunk.size()
		n += 1
	if not _step(n): return _result(false,"Cancelled. Previous trip retained.",bytes,attempts)
	var old := data.duplicate(true)
	data.disk = disk
	if not _fit(data,info.objects): return _result(false,"Cannot make room. Pins retained.",bytes,attempts)
	for sha in pending:
		if not _step(n):
			_fit(old,{})
			return _result(false,"Cancelled. Previous trip retained.",bytes,attempts)
		if not stream.write_verified(ROOT+sha+".bin",pending[sha],{"sha":sha,"size":pending[sha].size()}):
			_fit(old,{})
			return _result(false,"Cache write failed. Previous trip retained.",bytes,attempts)
	var specs := {}
	for id in plan.ids: specs[id] = stream.manifest.bands[id]
	var entry := {"catalog":catalog_sha,"base":base_sha,"title":plan.title,
		"start":plan.start,"objects":info.objects,"bands":specs}
	if data.current.has(region) and (data.current[region].title!=plan.title or data.current[region].catalog!=catalog_sha):
		data.previous[region] = data.current[region]
	data.current[region] = entry
	if not _save(data):
		_fit(old,{})
		return _result(false,"Index write failed. Previous trip retained.",bytes,attempts)
	return _result(true,"Verified and pinned %d chunks. Ready offline."%n,bytes,attempts)

func _change(action: String, disk := 0) -> Dictionary:
	writer.lock()
	var result := _edit(action,disk)
	writer.unlock()
	return result

func _edit(action: String, disk: int) -> Dictionary:
	var data := state()
	if data.is_empty(): return _result(false,"Unreadable trip index. No changes made.")
	var message := ""
	match action:
		"budget":
			if disk<=0 or disk<_size(_pins(data)): return _result(false,"Limit too small for existing pins.")
			data.disk = disk
			if not _fit(data,{}): return _result(false,"Cache cleanup failed.")
			message = "Disk limit saved."
		"unpin":
			data.current.erase(region)
			data.previous.erase(region)
			message = "Regional pins released. Cached files can now be evicted."
		"rollback":
			if not data.previous.has(region): return _result(false,"No previous trip.")
			var old: Dictionary = data.previous[region]
			if not compatible(old): return _result(false,"Previous trip requires a different base map.")
			for sha in old.objects:
				if stream.verified(ROOT+sha+".bin",{"sha":sha,"size":old.objects[sha]}).is_empty():
					return _result(false,"Previous trip is damaged. Current trip retained.")
			data.previous[region] = data.current[region]
			data.current[region] = old
			message = "Restored "+old.title+"."
	if not _save(data): return _result(false,"Cannot save trip settings.")
	return _result(true,message)

func set_budget(bytes: int) -> Dictionary:
	return _change("budget",bytes)

func rollback() -> Dictionary:
	return _change("rollback")

func unpin() -> Dictionary:
	return _change("unpin")
