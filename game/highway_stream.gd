extends RefCounted

const ROOT := "res://m3/pack/"
const CACHE := "user://m3/"
static func catalog() -> Dictionary:
	var empty := {"spawns":[],"cells":[],"bands":[],"span":4000}
	if not preload("res://terrain_grid.gd").valid(): return empty
	var path := ROOT+"catalog.json"
	if not FileAccess.file_exists(path) or not FileAccess.file_exists(ROOT+"catalog.sha256"): return empty
	var content := FileAccess.get_file_as_string(path)
	if content.sha256_text()!=FileAccess.get_file_as_string(ROOT+"catalog.sha256"): return empty
	return JSON.parse_string(content)

var manifest := catalog()
var origin_port := 0
var offline := false
var active := {}
var workers := {}
var required := {}
var blocked_trees := {}
var failed := {}
var stats := {"hits":0,"repairs":0,"bytes":0,"mounts":0,"retired":0,"failed":0,"decode_usec":0}

func _init():
	var args := OS.get_cmdline_user_args()
	offline = "--offline-cache" in args
	var index := args.find("--origin-port")
	if index>=0 and index+1<args.size(): origin_port = int(args[index+1])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE))
	for point in manifest.get("blocked_trees",[]):
		blocked_trees[Vector2(point[0],point[1])] = true
	for cell in manifest.cells:
		required[Vector2i(cell[0],cell[1])] = str(floori(cell[1]*250.0/manifest.span))

func verified(path: String, spec: Dictionary) -> PackedByteArray:
	var f := FileAccess.open(path,FileAccess.READ)
	if not f or f.get_length()!=int(spec.size): return PackedByteArray()
	var bytes := f.get_buffer(int(spec.size))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	if ctx.finish().hex_encode()!=spec.sha: return PackedByteArray()
	return bytes

# Only immutable source bytes cross the cache boundary. Never deserialize objects.
func prepare(id: String, spec: Dictionary) -> Dictionary:
	var path: String = CACHE+spec.sha+".bin"
	var bytes := verified(path,spec)
	var hit := not bytes.is_empty()
	var repair := not hit and FileAccess.file_exists(path)
	if not hit:
		if offline: return {}
		bytes = download(id,spec) if origin_port else verified(ROOT+id+".bin",spec)
		if bytes.is_empty(): return {}
		var stage := path+"."+str(OS.get_process_id())+".tmp"
		var f := FileAccess.open(stage,FileAccess.WRITE)
		if f:
			var ok := f.store_buffer(bytes)
			f.close()
			if ok: DirAccess.rename_absolute(ProjectSettings.globalize_path(stage),ProjectSettings.globalize_path(path))
	var start := Time.get_ticks_usec()
	var pack: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	for tile in pack.tiles:
		tile.band = id
	return {"pack":pack,"hit":hit,"repair":repair,"usec":Time.get_ticks_usec()-start}

func available(p: Vector2) -> bool:
	var key := Vector2i((p/250).floor())
	return not required.has(key) or active.has(required[key])

func update(district, pos: Vector2, immediate: bool):
	for id in manifest.bands:
		var lo: float = float(id)*manifest.span
		var distance := absf(pos.y-clampf(pos.y,lo,lo+manifest.span))
		if active.has(id):
			if distance>7000:
				district.unmount(id,active[id])
				active.erase(id)
				stats.retired+=1
			continue
		if distance>5200:
			if workers.has(id) and not workers[id].is_alive():
				workers[id].wait_to_finish()
				workers.erase(id)
			continue
		if failed.has(id) and not immediate and Time.get_ticks_msec()<failed[id]: continue
		if not workers.has(id):
			var thread := Thread.new()
			if thread.start(prepare.bind(id,manifest.bands[id]))!=OK: continue
			workers[id] = thread
		if workers[id].is_alive() and not immediate and (origin_port or distance>1750): continue
		var result: Dictionary = workers[id].wait_to_finish()
		workers.erase(id)
		if result.is_empty():
			failed[id] = Time.get_ticks_msec()+3000
			stats.failed+=1
			continue
		failed.erase(id)
		stats.hits+=int(result.hit)
		stats.repairs+=int(result.repair)
		stats.decode_usec+=result.usec
		if not result.hit: stats.bytes+=int(manifest.bands[id].size)
		active[id] = result.pack
		district.mount(id,result.pack)
		stats.mounts+=1

func close():
	for thread in workers.values(): thread.wait_to_finish()
	workers.clear()

# Optional loopback origin for exercising cold drives without bundled strips.
func download(id: String,spec: Dictionary) -> PackedByteArray:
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
				if client.request(HTTPClient.METHOD_GET,"/"+id+".bin",PackedStringArray())!=OK: return empty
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
