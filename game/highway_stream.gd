extends RefCounted

const ROOT := "res://m3/pack/"
const CACHE := "user://m3/"
const ELKO := "res://m3/elko/"
const SEATTLE := "res://m3/seattle/"
static func catalog(nevada := false, seattle := false) -> Dictionary:
	var empty := {"spawns":[],"cells":[],"bands":[],"span":4000}
	if not nevada and not seattle and not preload("res://terrain_grid.gd").valid(): return empty
	var root := SEATTLE if seattle else (ELKO if nevada else ROOT)
	var path := root+"catalog.json"
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(root+"catalog.sha256"): return empty
	var content := FileAccess.get_file_as_string(path)
	if content.sha256_text()!=FileAccess.get_file_as_string(root+"catalog.sha256"): return empty
	var meta: Dictionary = JSON.parse_string(content)
	if (nevada or seattle) and preload("res://terrain_grid.gd").verified_samples(root+"terrain.bin",meta.terrain).is_empty(): return empty
	return meta

# Optional drive diagnostics. Timings are collected by the main thread.
var profiling := OS.get_cmdline_user_args().has("--profile-stream")
var activation_usec := PackedInt64Array()
var attempts := 0
var attempt_lock := Mutex.new()
var manifest: Dictionary
var grid := false
var city := false
var source_root: String
var boxes := {}
var origin_port := 0
var offline := false
var pinned_only := false
var allowed := {}
var active := {}
var workers := {}
var required := {}
# The first generated way can begin inside a curated cell. Keep a braking
# margin around both carriageways without changing tile ownership.
const JOINS = {
	"3": Rect2(-3040,12105,80,145),
	"-3": Rect2(-4750,-11370,130,125)
}
var blocked_trees := {}
var failed := {}
var stats := {"hits":0,"repairs":0,"write_failures":0,"bytes":0,"mounts":0,"retired":0,"failed":0,"decode_usec":0}

func _init(nevada := false, seattle := false):
	city = seattle
	grid = nevada or city
	source_root = SEATTLE if city else (ELKO if nevada else ROOT)
	manifest = catalog(nevada,city)
	if grid:
		for id in manifest.bands:
			var coords = id.split("_")
			var span := Vector2.ONE*float(manifest.span)
			boxes[id] = Rect2(Vector2(int(coords[0]),int(coords[1]))*span,span)
	var args := OS.get_cmdline_user_args()
	offline = "--offline-cache" in args
	var index := args.find("--origin-port")
	if index>=0 and index+1<args.size(): origin_port = int(args[index+1])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
	if "--prepared-only" in args: use_pinned()
	for point in manifest.get("blocked_trees",[]):
		blocked_trees[Vector2(point[0],point[1])] = true
	for cell in manifest.cells:
		var z := floori(cell[1]*250.0/manifest.span)
		var x := floori(cell[0]*250.0/manifest.span)
		required[Vector2i(cell[0],cell[1])] = ("%d_%d"%[x,z]) if grid else str(z)

func use_pinned():
	offline = true
	pinned_only = true
	allowed = {}
	var store = preload("res://trip_store.gd").new(self)
	var entry: Dictionary = store.state().get("current",{}).get(store.region,{})
	if store.compatible(entry):
		allowed = entry.bands
		for id in allowed: manifest.bands[id] = allowed[id]

func verified(path: String, spec: Dictionary) -> PackedByteArray:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()!=int(spec.size): return PackedByteArray()
	var bytes := f.get_buffer(int(spec.size))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	if ctx.finish().hex_encode()!=spec.sha: return PackedByteArray()
	return bytes

# Buffered writes can report success before close fails. Reopen the staged
# bytes before publishing. A cache failure must not invalidate a verified
# in-memory chunk that is already available for the current drive.
func persist(path: String, bytes: PackedByteArray, spec: Dictionary) -> bool:
	return preload("res://trip_store.gd").new(self,false).persist(path,bytes,spec)

func write_verified(path: String, bytes: PackedByteArray, spec: Dictionary) -> bool:
	var stage := ProjectSettings.globalize_path(path+"."+str(OS.get_process_id())+".tmp")
	var f := FileAccess.open(stage,FileAccess.WRITE)
	if not f: return false
	var ok := f.store_buffer(bytes)
	f.close()
	if ok and not verified(stage,spec).is_empty():
		if DirAccess.rename_absolute(stage,ProjectSettings.globalize_path(path))==OK:
			return true
	DirAccess.remove_absolute(stage)
	return false

# Only immutable source bytes cross the cache boundary. Never deserialize objects.
func prepare(id: String, spec: Dictionary) -> Dictionary:
	if pinned_only and (not allowed.has(id) or allowed[id].sha!=spec.sha): return {}
	var path: String = CACHE+spec.sha+".bin"
	var bytes := verified(path,spec)
	var hit := not bytes.is_empty()
	var repair := not hit and FileAccess.file_exists(path)
	if not hit:
		if offline: return {}
		bytes = download(id,spec) if origin_port else verified(source_root+id+".bin",spec)
		if bytes.is_empty(): return {}
	var saved := hit or persist(path,bytes,spec)
	var start := Time.get_ticks_usec()
	if spec.has("raw_size"):
		bytes = bytes.decompress(int(spec.raw_size),FileAccess.COMPRESSION_GZIP)
		if bytes.is_empty(): return {}
	var pack: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	for tile in pack.tiles:
		tile.band = id
	return {"pack":pack,"hit":hit,"repair":repair and saved,"saved":saved,"usec":Time.get_ticks_usec()-start}

func available(p: Vector2) -> bool:
	if not grid:
		for id in JOINS:
			if not active.has(id) and JOINS[id].has_point(p): return false
	var key := Vector2i((p/250).floor())
	return not required.has(key) or active.has(required[key])

func prefetch_distance() -> float:
	return 1450 if city else (3100 if grid else 5200)

func update(district, pos: Vector2, immediate: bool):
	for id in manifest.bands:
		var distance: float
		if grid:
			var box: Rect2 = boxes[id]
			distance = pos.distance_to(pos.clamp(box.position,box.end))
		else:
			var lo: float = float(id)*manifest.span
			distance = absf(pos.y-clampf(pos.y,lo,lo+manifest.span))
		if active.has(id):
			if distance>(2050 if city else (4600 if grid else 7000)):
				district.unmount(id,active[id])
				active.erase(id)
				stats.retired+=1
			continue
		if distance>prefetch_distance():
			if workers.has(id) and not workers[id].is_alive():
				workers[id].wait_to_finish()
				workers.erase(id)
			continue
		if failed.has(id) and not immediate and Time.get_ticks_msec()<failed[id]: continue
		if not workers.has(id):
			var thread := Thread.new()
			if thread.start(prepare.bind(id,manifest.bands[id]))!=OK: continue
			workers[id] = thread
		if workers[id].is_alive() and not immediate and (origin_port or distance>(750 if city else 1750)): continue
		var result: Dictionary = workers[id].wait_to_finish()
		workers.erase(id)
		if result.is_empty():
			failed[id] = Time.get_ticks_msec()+3000
			stats.failed+=1
			continue
		failed.erase(id)
		stats.write_failures+=int(not result.saved)
		stats.hits+=int(result.hit)
		stats.repairs+=int(result.repair)
		stats.decode_usec+=result.usec
		if not result.hit: stats.bytes+=int(manifest.bands[id].size)
		active[id] = result.pack
		var start := Time.get_ticks_usec() if profiling else 0
		district.mount(id,result.pack)
		if profiling: activation_usec.append(Time.get_ticks_usec()-start)
		stats.mounts+=1

func close():
	for thread in workers.values(): thread.wait_to_finish()
	workers.clear()

# Optional loopback origin for exercising cold drives without bundled strips.
func download(id: String,spec: Dictionary) -> PackedByteArray:
	attempt_lock.lock()
	attempts+=1
	attempt_lock.unlock()
	var client := HTTPClient.new()
	var empty := PackedByteArray()
	if client.connect_to_host("127.0.0.1",origin_port)!=OK: return empty
	var deadline := Time.get_ticks_msec()+2500
	var requested := false
	var payload := PackedByteArray()
	while Time.get_ticks_msec()<deadline:
		if client.poll()!=OK: return empty
		match client.get_status():
			HTTPClient.STATUS_CONNECTED:
				if requested: break
				if client.request(HTTPClient.METHOD_GET,("/seattle/" if city else ("/elko/" if grid else "/"))+id+".bin",PackedStringArray())!=OK: return empty
				requested = true
			HTTPClient.STATUS_BODY:
				if client.get_response_code()!=200 or client.get_response_body_length()!=int(spec.size): return empty
				payload.append_array(client.read_response_body_chunk())
				if payload.size()>=int(spec.size): break
			HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING, HTTPClient.STATUS_RESOLVING:
				OS.delay_msec(1)
			_: return empty
	if payload.size()!=int(spec.size): return empty
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(payload)
	return payload if ctx.finish().hex_encode()==spec.sha else empty
