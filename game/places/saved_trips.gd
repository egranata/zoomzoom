extends "res://trip_store.gd"

const Geo = preload("res://places/geo.gd")
const Stream = preload("res://highway_stream.gd")

# Save the paused preview, not the launch address. A driver can have crossed
# many tiles (and moved the physics origin) before choosing a destination.
func capture(gps) -> Dictionary:
	var game = gps.game
	var gen = game.generator()
	var pos:Vector2 = gps.position2()
	var origin := Geo.unproject(game.district.data.origin,pos)
	origin.label = "%.5f, %.5f"%[origin.lat,origin.lon]
	for place in Geo.places().slice(0,21):
		if Geo.project(game.district.data.origin,place).distance_to(pos)<100:
			origin.label = place.label
			break
	var path:Dictionary = gps.pending.duplicate()
	path.erase("roads")
	if path.points.size()<2 or not Geo.valid(origin):
		return _result(false,"Choose a longer drive to save.")
	var snapshot := {
		"format":1,"origin":origin,"destination":gps.candidate,"route":path,
		"start":Transform3D(Basis(Vector3.UP,game.car.rotation.y),game.car.map_position),
		"host":300 if game.live else (200 if stream.city else (100 if stream.grid else 0)),
		"bands":{},"tiles":{},"graph":{},"photo":false,"version":"","generated":gen!=null,
		"anchor":origin,"base":"" if game.live else base_sha
	}
	if gen:
		snapshot.photo = gen.settings.photo if gps.draft.photo==null else gps.draft.photo
		snapshot.version = gen.settings.version
		if game.live:
			# Keep the original Mercator chart even after leaving its first tile.
			snapshot.anchor = {"lat":gen.settings.lat,"lon":gen.settings.lon,"label":"Chart origin"}
		var line := PackedVector2Array([pos])
		line.append_array(path.points)
		for key in preload("res://places/drive_cache.gd").corridor(gen,line):
			if not gps.draft.protected.has(key): return _result(false,"Missing start scenery. Move closer to the road and preview again.")
			snapshot.tiles[key] = gps.draft.protected[key]
			# Preserve the remote graph used by GPS after a wrong turn.
			# Only nearby meshes will be resident when the trip reopens.
			snapshot.graph[key] = gps.draft.roads[key]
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
	data.saved[key] = {"objects":objects,"title":title,"catalog":catalog_sha}
	if not _save(data): return _result(false,"Could not update the offline map index.")
	return _result(true,"Saved for offline driving. Open Saved trips from the start screen.")

func remove(key:String) -> bool:
	writer.lock()
	var data := state()
	var ok:bool = data and data.saved.erase(key) and _save(data)
	writer.unlock()
	return ok

func reopen(key:String) -> Dictionary:
	var entry:Dictionary = state().get("saved",{}).get(key,{})
	if not entry: return {"error":"Saved trip unavailable."}
	var bytes := PackedByteArray()
	for sha in entry.objects:
		var chunk:PackedByteArray = stream.verified(ROOT+sha+".bin",{"sha":sha,"size":entry.objects[sha]})
		if not chunk: return {"error":"Missing or damaged trip data. Remove this trip and prepare it again."}
		if sha==key: bytes = chunk
	var trip = bytes_to_var(bytes)
	if not trip is Dictionary or trip.get("format")!=1: return {"error":"Unsupported saved trip format."}
	var expected := {key:float(bytes.size())}
	for spec in trip.tiles.values()+trip.bands.values():
		expected[spec.sha] = float(spec.size)
	if expected!=entry.objects: return {"error":"Damaged trip index. Remove this trip and prepare it again."}
	if trip.host!=300:
		var source = Stream.new(trip.host==100,trip.host==200)
		var current = preload("res://trip_store.gd").new(source)
		if not current.base_sha or current.base_sha!=trip.base:
			return {"error":"This trip needs a different base map."}
	return trip
