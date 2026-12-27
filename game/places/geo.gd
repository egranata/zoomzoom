extends RefCounted
const Stream = preload("res://highway_stream.gd")
const FILE := "user://places.json"
static var index:Array = []
static var regions := {}

static func places() -> Array:
	if index.is_empty(): index = JSON.parse_string(FileAccess.get_file_as_string("res://places/index.json"))
	return index

static func valid(p:Dictionary) -> bool:
	if typeof(p.get("lat")) not in [TYPE_INT,TYPE_FLOAT] or typeof(p.get("lon")) not in [TYPE_INT,TYPE_FLOAT]: return false
	if p.has("start"):
		if typeof(p.start) not in [TYPE_INT,TYPE_FLOAT]: return false
		var known := false
		for candidate in places().slice(0,21):
			if candidate.start==p.start and candidate.lat==p.lat and candidate.lon==p.lon: known = true
		if not known: return false
	return absf(p.lat)<=84 and absf(p.lon)<180 and p.get("label") is String and not p.label.is_empty()

static func coordinates(lat:String,lon:String) -> Dictionary:
	if not lat.is_valid_float() or not lon.is_valid_float(): return {}
	var p := {"lat":float(lat),"lon":float(lon),"label":"%.6f, %.6f"%[float(lat),float(lon)]}
	return p if valid(p) else {}

static func prefs() -> Dictionary:
	var state := {"recent":[],"saved":[],"search":{},"options":{"bindings":{},"response":100,"damping":100,"reduced":false,"large":false,"reverse_start":false,"weather":0,"changing":false,"weather_seed":731,"lights":0,"hour":14,"rate":1,"damage":true,"unlimited":true,"tank":100,"engine":70,"road":70,"ambient":70,"model":0,"abs_enabled":true,"traction_control":true,"traffic":2,"pedestrians":true,"online":false,"photo":true,"quality":0,"transfer":33554432,"memory":402653184}}
	if FileAccess.file_exists(FILE):
		var d = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if d is Dictionary:
			for key in state:
				if typeof(d.get(key))==typeof(state[key]):
					if key=="options":
						for k in state.options:
							var value = d.options.get(k)
							if typeof(value)==typeof(state.options[k]) or (typeof(state.options[k])==TYPE_INT and typeof(value)==TYPE_FLOAT): state.options[k] = value
					elif key=="search": state.search = d.search
					else: state[key] = d[key].filter(func(p): return p is Dictionary and valid(p))
	for channel in ["engine","road","ambient"]:
		state.options[channel] = clampi(int(state.options[channel]),0,100)
	state.options.bindings = preload("res://bindings.gd").validate(state.options.bindings)
	for key in ["response","damping"]:
		state.options[key] = int(state.options[key])
		if state.options[key] not in [70,100,130]: state.options[key] = 100
	state.options.weather = clampi(int(state.options.weather),0,2)
	state.options.weather_seed = clampi(int(state.options.weather_seed),0,999999)
	state.options.lights = clampi(int(state.options.lights),0,2)
	state.options.hour = clampi(int(state.options.hour),0,23)
	state.options.rate = int(state.options.rate)
	if state.options.rate not in [0,1,10,60,600]: state.options.rate = 1
	state.options.tank = clampi(int(state.options.tank),0,100)
	state.options.model = clampi(int(state.options.model),0,2)
	state.options.traffic = clampi(int(state.options.traffic),0,3)
	state.options.quality = clampi(int(state.options.quality),0,2)
	state.options.memory = clampi(int(state.options.memory),134217728,68719476736)
	state.options.transfer = clampi(int(state.options.transfer),0,68719476736)
	return state

static func offline() -> bool:
	var a := OS.get_cmdline_user_args()
	return "--offline-cache" in a or "--prepared-only" in a

static func save(state:Dictionary) -> bool:
	var f := FileAccess.open(FILE+".tmp",FileAccess.WRITE)
	if not f: return false
	var ok := f.store_string(JSON.stringify(state,"",true,true))
	f.close()
	return ok and DirAccess.rename_absolute(FILE+".tmp",FILE)==OK

static func remember(p:Dictionary,key:String) -> bool:
	var state := prefs()
	var items:Array = state[key]
	for old in items:
		if old.lat==p.lat and old.lon==p.lon:
			items.erase(old)
			if key=="saved": return save(state)
			break
	items.push_front(p)
	if items.size()>50: items.pop_back()
	return save(state)

static func project(origin:Dictionary,p:Dictionary) -> Vector2:
	var z:float = (origin.lat-p.lat)*origin.north_per_degree
	if origin.get("mercator",false):
		z = rad_to_deg(asinh(tan(deg_to_rad(origin.lat)))-asinh(tan(deg_to_rad(p.lat))))*origin.east_per_degree
	return Vector2((p.lon-origin.lon)*origin.east_per_degree,z)

static func unproject(origin:Dictionary,p:Vector2) -> Dictionary:
	var lat:float = origin.lat-p.y/origin.north_per_degree
	if origin.get("mercator",false):
		lat = rad_to_deg(atan(sinh(asinh(tan(deg_to_rad(origin.lat)))-deg_to_rad(p.y/origin.east_per_degree))))
	return {"lat":lat,"lon":origin.lon+p.x/origin.east_per_degree,"label":"Current location"}

static func bounds(origin:Dictionary) -> Rect2:
	var nw := project(origin,{"lat":84.,"lon":-180.})
	var se := project(origin,{"lat":-84.,"lon":180.})
	return Rect2(nw,se-nw).grow(-12.)

static func region(id:int) -> Dictionary:
	if not regions.has(id):
		var meta:Dictionary = Stream.catalog(id==100,id==200)
		var cells := {}
		for pair in meta.get("cells",[]): cells[Vector2i(pair[0],pair[1])] = true
		var origin:Dictionary = meta.get("origin",{})
		if id==0:
			var city:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://city.json"))
			origin = city.origin
			for pair in city.coverage.cells: cells[Vector2i(pair[0],pair[1])] = true
		regions[id] = {"origin":origin,"cells":cells}
	return regions[id]

static func match_region(p:Dictionary) -> int:
	for id in [200,100,0]:
		var center:Vector2 = {200:Vector2(-122.336,47.623),100:Vector2(-115.763,40.833),0:Vector2(-114.039,46.837)}[id]
		if center.distance_to(Vector2(p.lon,p.lat))>1.5: continue
		var map := region(id)
		if map.origin and map.cells.has(Vector2i((project(map.origin,p)/250.).floor())): return id
	return 300

# One-way approaches whose only onward connection is explicitly private.
# Match source node IDs too so unrelated generated ways are unaffected.
static func private_approach(road:Dictionary) -> bool:
	var nodes:Array = road.get("nodes",[])
	if nodes.is_empty(): return false
	match road.get("id",""):
		"1541091922": return nodes[-1]=="14029486745" # Humdinger Lane
		"98239862": return nodes[-1]=="1136502915" # 11th Avenue SW approach
		"223565743": return nodes[-1]=="2324487525" # 11th Avenue SW passage
	return false

static func nearby(roads:Array,at:Vector2,max_range:=240.,reverse_start:=false) -> Dictionary:
	var best := max_range
	var hit := {}
	for road in roads:
		if private_approach(road): continue
		if road.tags.get("access","") in ["private","no"] or road.tags.has("tunnel"): continue
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			var d := a.direction_to(b)
			if d==Vector2.ZERO: continue
			var pad := minf(4.,a.distance_to(b)*.4)
			var q := Geometry2D.get_closest_point_to_segment(at,a+d*pad,b-d*pad)
			var score := q.distance_to(at)+(25. if road.tags.highway=="service" else 0.)
			if score>=best: continue
			best = score
			if road.get("forward",1)==0: d = -d
			elif road.get("backward",0)>0 and road.tags.get("oneway","no") in ["no","0","false"]:
				if reverse_start: d = -d
				q += Vector2(-d.y,d.x)*minf(1.6,maxf(0.,road.get("width",0.)*.5-1.2))
			hit = {"point":q,"direction":d,"road":road.id}
	return hit

static func host(p:Dictionary) -> int:
	var region_id := match_region(p)
	if region_id!=300: return region_id
	# A coordinate start outside installed cells can still reach them.
	# Select a common frame for the whole drive, including its first tile.
	for id in [200,100,0]:
		var center:Vector2 = {200:Vector2(-122.336,47.623),100:Vector2(-115.763,40.833),0:Vector2(-114.039,46.837)}[id]
		if center.distance_to(Vector2(p.lon,p.lat))>2.2: continue
		var map := region(id)
		if not map.origin: continue
		var q := project(map.origin,p)
		for key in map.cells:
			if (Vector2(key)*250.).distance_squared_to(q)<50500.*50500.: return id
	return 300
