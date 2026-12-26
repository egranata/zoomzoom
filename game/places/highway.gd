extends RefCounted

# Long routes need road geometry before deciding which terrain to download.
const Geo = preload("res://places/geo.gd")
const Store = preload("res://trip_store.gd")
const ROOT := "user://m3/"
const LIMIT := 4194304
static var last_request := -2000
var origin:Dictionary
var start:Vector2
var goal:Vector2
var url:String
var link:String
var spec := {}

func _init(frame:Dictionary,at:Vector2,dest:Dictionary):
	origin = frame
	start = at
	goal = Geo.project(frame,dest)
	var p := Geo.unproject(frame,at)
	var provider := OS.get_environment("ZOOMZOOM_OSRM").trim_suffix("/")
	if provider.is_empty(): provider = "https://router.project-osrm.org"
	var ends := "%.5f,%.5f;%.5f,%.5f"%[p.lon,p.lat,dest.lon,dest.lat]
	url = provider+"/route/v1/driving/"+ends+"?overview=full&geometries=geojson&steps=true"
	link = ROOT+"route_"+url.sha256_text()+".json"

func cached(cache) -> Dictionary:
	if not FileAccess.file_exists(link): return {}
	var meta = JSON.parse_string(FileAccess.get_file_as_string(link))
	if not meta is Dictionary or not meta.get("sha") is String or not Store.new(cache,false)._digest(meta.sha): return {}
	if typeof(meta.get("size")) not in [TYPE_INT,TYPE_FLOAT] or meta.size<1 or meta.size>LIMIT: return {}
	var data:PackedByteArray = cache.verified(ROOT+meta.sha+".bin",meta)
	if not data: return {}
	spec = meta
	return parse(data)

func save(cache,data:PackedByteArray) -> bool:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	spec = {"sha":ctx.finish().hex_encode(),"size":data.size()}
	if not cache.persist(ROOT+spec.sha+".bin",data,spec): return false
	var text := JSON.stringify(spec)
	return cache.write_verified(link,text.to_utf8_buffer(),{"sha":text.sha256_text(),"size":text.length()})

func parse(data:PackedByteArray) -> Dictionary:
	if data.size()>LIMIT: return {}
	var body = JSON.parse_string(data.get_string_from_utf8())
	if not body is Dictionary or not body.get("code") is String or body.code!="Ok": return {}
	var routes = body.get("routes")
	if not routes is Array or not routes or not routes[0] is Dictionary: return {}
	var legs = routes[0].get("legs")
	if not legs is Array or legs.size()!=1 or not legs[0] is Dictionary: return {}
	var steps = legs[0].get("steps")
	if not steps is Array: return {}
	var line := PackedVector2Array()
	var speeds := PackedFloat32Array()
	var names := []
	var turns := {}
	var length := 0.
	for step in steps:
		if not step is Dictionary or not step.get("geometry") is Dictionary or not step.get("maneuver") is Dictionary: return {}
		var coords = step.geometry.get("coordinates")
		if not coords is Array or not coords or not step.get("name") is String: return {}
		var title:String = step.name.left(70)
		if not title: title = str(step.get("ref","")).left(45)
		if not title: title = "the road"
		var action := str(step.maneuver.get("type",""))
		var side := str(step.maneuver.get("modifier",""))
		if line and action not in ["depart","arrive","notification"]:
			var verb:String = {"on ramp":"Take the ramp","off ramp":"Exit","merge":"Merge","fork":"Keep","roundabout":"Enter roundabout","rotary":"Enter roundabout"}.get(action,"Turn")
			if side=="straight": verb = "Continue"
			elif side=="uturn": verb = "Make a U-turn"
			elif side: verb += " "+side.left(15)
			turns[line.size()-1] = verb+" · "+title
		# Preserve the provider's per-step timing where available.
		var speed := 20.
		var metres = step.get("distance")
		var seconds = step.get("duration")
		if typeof(metres) in [TYPE_FLOAT,TYPE_INT] and typeof(seconds) in [TYPE_FLOAT,TYPE_INT] and seconds>0 and metres>0:
			speed = clampf(metres/seconds,1.,38.)
		for index in coords.size():
			var c = coords[index]
			if not c is Array or c.size()!=2: return {}
			var place := {"lon":c[0],"lat":c[1],"label":title}
			if not Geo.valid(place): return {}
			var point := Geo.project(origin,place)
			if line:
				var gap := point.distance_to(line[-1])
				if index==0 and gap>1.: return {}
				if gap<.05: continue
				if gap>50000.: return {}
				length += gap
				names.append(title)
			speeds.append(speed)
			line.append(point)
			if line.size()>100000: return {}
	if line.size()<2 or start.distance_to(line[0])>90 or goal.distance_to(line[-1])>240: return {}
	return {"points":line,"speeds":speeds,"names":names,"turns":turns,"roads":PackedVector2Array(),"length":length,"snap":goal.distance_to(line[-1])}
