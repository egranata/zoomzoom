extends "res://trip_store.gd"

const Geo = preload("res://places/geo.gd")
const Stream = preload("res://highway_stream.gd")

# Save the paused preview, not the launch address. A driver can have crossed
# many tiles (and moved the physics origin) before choosing a destination.
func capture(gps,checkpoint:=false) -> Dictionary:
	var game = gps.game
	var gen = game.generator()
	var pos:Vector2 = gps.position2()
	var origin := Geo.unproject(game.district.data.origin,pos)
	origin.label = "%.5f, %.5f"%[origin.lat,origin.lon]
	for place in Geo.places().slice(0,21):
		if Geo.project(game.district.data.origin,place).distance_to(pos)<100:
			origin.label = place.label
			break
	var start := Transform3D(Basis(Vector3.UP,game.car.rotation.y),game.car.map_position)
	if game.car.reset_pending or game.car.basis.y.y<.88 or not preload("res://roadside.gd").clear_pose(game.car,start,null,false):
		return _result(false,"Move to a clear, level spot before saving.")
	var free_drive:bool = checkpoint and not gps.route
	var path:Dictionary = (gps.route if checkpoint else gps.pending).duplicate()
	var destination:Dictionary = gps.destination if checkpoint else gps.candidate
	var cache = gps.drive if checkpoint else gps.draft
	var streets:PackedVector2Array = gps.loaded_roads() if checkpoint else gps.pending.roads
	if free_drive:
		path = {"points":PackedVector2Array([pos]),"length":0.}
		destination = origin
	path.erase("roads")
	if (not free_drive and path.points.size()<2) or not Geo.valid(origin):
		return _result(false,"Choose a longer drive to save.")
	var snapshot := {
		"format":1,"origin":origin,"destination":destination,"route":path,
		"goal":Vector2.INF if free_drive else Geo.project(game.district.data.origin,destination),
		"drive":preload("res://places/drive_state.gd").capture(game),
		"free_drive":free_drive,"cursor":gps.cursor if checkpoint and not free_drive else 0,
		"streets":preview_streets(path.points,streets),
		"start":start,
		"host":300 if game.live else (200 if stream.city else (100 if stream.grid else 0)),
		"bands":{},"tiles":{},"graph":{},"photo":false,"version":"","generated":gen!=null,
		"anchor":origin,"base":"" if game.live else base_sha
	}
	if gen:
		snapshot.photo = gen.settings.photo if cache.photo==null else cache.photo
		snapshot.version = gen.settings.version
		if game.live:
			# Keep the original Mercator chart even after leaving its first tile.
			snapshot.anchor = {"lat":gen.settings.lat,"lon":gen.settings.lon,"label":"Chart origin"}
		var line := PackedVector2Array([pos])
		line.append_array(path.points.slice(snapshot.cursor))
		for key in preload("res://places/drive_cache.gd").corridor(gen,line):
			var tile:Dictionary = gen.tiles.get(key,{})
			var spec:Dictionary = cache.protected.get(key,gen.settings.get("saved_tiles",{}).get(key,tile.get("object",{})))
			if not spec: return _result(false,"Missing start scenery. Move closer to the road and preview again.")
			snapshot.tiles[key] = spec
			# Preserve the remote graph used by GPS after a wrong turn.
			# Only nearby meshes will be resident when the trip reopens.
			snapshot.graph[key] = cache.roads.get(key,tile.get("roads",[]))
	if not game.live:
		var points := [pos]
		points.append_array(Array(path.points))
		for id in band_ids(points):
			if stream.pinned_only and not stream.allowed.has(id): continue
			snapshot.bands[id] = stream.manifest.bands[id]
	writer.lock()
	var result := _publish(snapshot)
	writer.unlock()
	return result

# The router may have inspected a whole region. Keep at most 128 KiB of
# street context around this route, independent of the car's live road graph.
func preview_streets(points:PackedVector2Array,roads:PackedVector2Array) -> PackedVector2Array:
	var box := Rect2(points[0],Vector2.ZERO)
	for point in points: box = box.expand(point)
	box = box.grow(maxf(500.,box.size.length()*.3))
	var nearby := PackedVector2Array()
	for i in range(1,roads.size(),2):
		if not box.intersects(Rect2(roads[i-1],roads[i]-roads[i-1]).abs(),true): continue
		nearby.append(roads[i-1])
		nearby.append(roads[i])
		if nearby.size()>=16384: break
	return nearby

func _publish(snapshot:Dictionary) -> Dictionary:
	var data := state()
	if not data: return _result(false,"Cannot read the offline map index.")
	var objects := {}
	var pending := {}
	for spec in snapshot.tiles.values():
		if stream.verified(ROOT+spec.sha+".bin",spec).is_empty():
			return _result(false,"Scenery changed. Preview this trip again.")
		objects[spec.sha] = spec.size
	for id in snapshot.bands:
		var spec:Dictionary = snapshot.bands[id]
		if stream.verified(ROOT+spec.sha+".bin",spec).is_empty():
			# Only the installed pack may fill gaps. Save never downloads.
			var chunk:PackedByteArray = stream.verified(stream.source_root+id+".bin",spec)
			if not chunk: return _result(false,"Could not verify installed map "+id+".")
			pending[spec.sha] = chunk
		objects[spec.sha] = spec.size
	# Variant encoding preserves integer maneuver indices and packed geometry.
	var bytes := var_to_bytes(snapshot)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	var key := ctx.finish().hex_encode()
	objects[key] = bytes.size()
	pending[key] = bytes
	if not _fit(data,objects): return _result(false,"Increase the disk limit in Offline maps or remove a saved trip.")
	for sha in pending:
		if not stream.write_verified(ROOT+sha+".bin",pending[sha],{"sha":sha,"size":objects[sha]}):
			return _result(false,"Could not write the trip. Check free space.")
	var title := "%s   →   %s   ·   %.1f mi"%[snapshot.origin.label,snapshot.destination.label.left(42),snapshot.route.length/1609.344]
	if snapshot.get("free_drive",false):
		title = "%s   ·   Free drive"%snapshot.origin.label
	if snapshot.has("drive"):
		title += "   ·   "+preload("res://vehicles.gd").MODELS[snapshot.drive.options.model].title+"   ·   %.1f mi driven"%(snapshot.drive.distance/1609.344)
	data.saved[key] = {"objects":objects,"title":title,"catalog":catalog_sha}
	if not _save(data): return _result(false,"Could not update the offline map index.")
	return _result(true,"Saved for offline driving. Open Saved trips from the start screen.")

func remove(key:String) -> bool:
	writer.lock()
	var data := state()
	var ok:bool = data and data.saved.erase(key) and _save(data)
	writer.unlock()
	return ok

# Selection reads only the verified trip snapshot. Driving still rechecks
# every pinned object, even if a previous preview succeeded.
func route_preview(key:String) -> Dictionary:
	var trip := _read_trip(key,false)
	if trip.has("error"): return trip
	var p:Vector3 = trip.start.origin
	var points:PackedVector2Array = trip.route.points
	# Older saves only recorded the road endpoint and polyline.
	return {"start":Vector2(p.x,p.z),"goal":trip.get("goal",points[-1]),
		"points":points,"roads":trip.get("streets",PackedVector2Array())}

func reopen(key:String) -> Dictionary:
	return _read_trip(key,true)

func _read_trip(key:String,full:bool) -> Dictionary:
	var entry:Dictionary = state().get("saved",{}).get(key,{})
	if not entry: return {"error":"Saved trip unavailable."}
	var bytes := PackedByteArray()
	for sha in entry.objects:
		if not full and sha!=key: continue
		var chunk:PackedByteArray = stream.verified(ROOT+sha+".bin",{"sha":sha,"size":entry.objects[sha]})
		if not chunk: return {"error":"Missing or damaged trip data. Remove this trip and prepare it again."}
		if sha==key: bytes = chunk
	var trip = bytes_to_var(bytes)
	if not trip is Dictionary or trip.get("format")!=1: return {"error":"Unsupported saved trip format."}
	if not trip.get("start") is Transform3D or not trip.get("free_drive",false) is bool:
		return {"error":"Damaged saved position. Choose another trip."}
	var axes:Basis = trip.start.basis
	if not trip.start.is_finite() or not axes.y.is_equal_approx(Vector3.UP) or not is_equal_approx(axes.determinant(),1.) or not (axes.transposed()*axes).is_equal_approx(Basis.IDENTITY):
		return {"error":"Damaged saved position. Choose another trip."}
	if not trip.get("route") is Dictionary or not trip.route.get("points") is PackedVector2Array or trip.route.points.size()<(1 if trip.get("free_drive",false) else 2):
		return {"error":"Damaged saved route. Remove this trip and prepare it again."}
	if trip.has("drive") and not preload("res://places/drive_state.gd").valid(trip.drive):
		return {"error":"Damaged vehicle state. Choose another trip."}
	if not trip.get("cursor",0) is int or trip.get("cursor",0)<0 or trip.get("cursor",0)>maxi(0,trip.route.points.size()-2):
		return {"error":"Damaged saved route. Remove this trip and prepare it again."}
	var expected := {key:float(bytes.size())}
	for spec in trip.tiles.values()+trip.bands.values():
		expected[spec.sha] = float(spec.size)
	if expected!=entry.objects: return {"error":"Damaged trip index. Remove this trip and prepare it again."}
	if full and trip.host!=300:
		var source = Stream.new(trip.host==100,trip.host==200)
		var current = preload("res://trip_store.gd").new(source)
		if not current.base_sha or current.base_sha!=trip.base:
			return {"error":"This trip needs a different base map."}
	return trip
