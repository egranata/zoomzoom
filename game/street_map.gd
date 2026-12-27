extends Control

# Map and road lookup share a spatial index. Index short segments, not
# whole ways, since one US-93 way can be longer than the visible map.
const CELL := 96.0
const SCALE := .68
const CENTER := Vector2(131,94)
const NEAR := 60.0
var district
var car
var grid := {}
var coverage := {}
var origin: Dictionary
var ink := Node2D.new()
var arrow := Polygon2D.new()
const TRAIL_LIMIT := 512
var route := PackedVector2Array()
var trail := PackedVector2Array()
var trace := Node2D.new()
var trip := Label.new()
var trip_metres := 0.0
var last_point := Vector2.INF
var anchor := Vector2(INF,INF)

func _ready() -> void:
	origin = district.data.origin
	for pair in district.data.coverage.cells:
		coverage[Vector2i(pair[0],pair[1])] = true
	coverage.merge(district.stream.required)
	index_ways("",district.data.roads)
	for id in district.stream.active:
		index_ways(id,district.stream.active[id].roads)
	district.roads_added.connect(index_ways)
	district.roads_removed.connect(remove_ways)
	add_child(ink)
	ink.draw.connect(draw_roads)
	add_child(trace)
	trace.draw.connect(draw_trail)
	trip.position = Vector2(7,157)
	trip.add_theme_font_size_override("font_size",14)
	trip.add_theme_constant_override("outline_size",5)
	trip.add_theme_color_override("font_color",Color("ffce73"))
	add_child(trip)
	reset_trail(true)
	arrow.polygon = PackedVector2Array([Vector2(0,-11),Vector2(8,9),Vector2(0,5),Vector2(-8,9)])
	arrow.color = Color("65f4db")
	arrow.position = CENTER
	add_child(arrow)
	var compass := Label.new()
	compass.text = "N ↑"
	compass.position = Vector2(9,6)
	compass.add_theme_constant_override("outline_size",5)
	add_child(compass)
	visibility_changed.connect(update_view)

# Recovery moves the car outside the physics path. Start a fresh line
# there, preserving mileage unless the entire drive is restarted.
func reset_trail(restart: bool) -> void:
	last_point = Vector2.INF
	trail.clear()
	trace.queue_redraw()
	if restart:
		trip_metres = 0.
		trip.text = "TRIP   0.00 mi"

func record_point(p: Vector2) -> void:
	if last_point.is_finite():
		var distance := last_point.distance_to(p)
		if distance<.01: return
		var before := roundi(trip_metres/16.09344)
		trip_metres += distance
		var hundredths := roundi(trip_metres/16.09344)
		if before!=hundredths:
			trip.text = "TRIP   %.2f mi" % (hundredths*.01)
	last_point = p
	if trail.is_empty() or trail[-1].distance_squared_to(p)>=9.:
		if trail.size()==TRAIL_LIMIT: trail.remove_at(0)
		trail.append(p)
		trace.queue_redraw()

func draw_trail() -> void:
	if trail.size()<2 or not anchor.is_finite(): return
	var points := PackedVector2Array()
	for p in trail: points.append((p-anchor)*SCALE)
	trace.draw_polyline(points,Color("ffce73"),2.6,true)

func cell(p: Vector2) -> Vector2i:
	return Vector2i((p/CELL).floor())

func inside(p: Vector2) -> bool:
	if district.has_method("predicted"): return true
	return coverage.has(Vector2i((p/district.data.tile_size).floor()))

func near_edge(p: Vector2) -> bool:
	for d in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
		if not inside(p+d*80): return true
	return false

var posted_mph := 0

static func posted(tags:Dictionary,forward:bool) -> int:
	var key := "maxspeed:forward" if forward else "maxspeed:backward"
	var raw := str(tags.get(key,tags.get("maxspeed",""))).strip_edges().to_lower()
	var number := raw.trim_suffix("mph").trim_suffix("km/h").strip_edges()
	if not number.is_valid_float(): return 0
	var value := number.to_float() if raw.ends_with("mph") else number.to_float()/1.609344
	return roundi(value) if value>=1 and value<=150 else 0

func road_label(p: Vector2,forward: Vector2) -> String:
	posted_mph = 0
	var best_surface := INF
	var best := INF
	var result := ""
	var nearby := false
	var key := cell(p)
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			for seg in grid.get(Vector2i(x,y),[]):
				var a: Vector2 = seg[0]
				var b: Vector2 = seg[1]
				var distance := p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
				if distance > NEAR: continue
				# Prefer a road matching the car's axis inside an intersection.
				var on_road: bool = distance <= seg[2]+.7
				var score := distance + NEAR
				if on_road:
					score = distance*.2 + 8*(1-absf(forward.dot(a.direction_to(b))))
					if score < best_surface:
						best_surface = score
						posted_mph = posted(seg[6],forward.dot(b-a)>=0.)
				if seg[3] and score < best:
					best = score
					result = seg[3]
					nearby = not on_road
	if result: return ("Near " if nearby else "") + result
	return "%.5f, %.5f" % [origin.lat-p.y/origin.north_per_degree,origin.lon+p.x/origin.east_per_degree]

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("0c1829ee"))

func _process(_delta: float) -> void:
	if visible: update_view()

func update_view() -> void:
	if not visible or not is_node_ready(): return
	var p := Vector2(car.map_position.x,car.map_position.z)
	if p.distance_squared_to(anchor)>48*48:
		anchor = p
		ink.queue_redraw()
		trace.queue_redraw()
	ink.position = CENTER+(anchor-p)*SCALE
	trace.position = ink.position
	arrow.rotation = Vector2.UP.angle_to(-Vector2(car.basis.z.x,car.basis.z.z))

func draw_roads() -> void:
	if not anchor.is_finite(): return
	var key := cell(anchor)
	var seen := {}
	for x in range(key.x-3,key.x+4):
		for y in range(key.y-3,key.y+4):
			for seg in grid.get(Vector2i(x,y),[]):
				if seen.has(seg): continue
				seen[seg] = true
				var a: Vector2 = (seg[0]-anchor)*SCALE
				var b: Vector2 = (seg[1]-anchor)*SCALE
				var tint := Color("ae8b53") if seg[4] else Color("59738c")
				ink.draw_line(a,b,tint,maxf(2,seg[2]*SCALE*1.7),true)

	if route.size()>1:
		var points := PackedVector2Array()
		for p in route: points.append((p-anchor)*SCALE)
		ink.draw_polyline(points,Color("46bfff"),5,true)
		ink.draw_circle(points[-1],6,Color("ff837d"))

	for pump in pumps:
		var pos:Vector2 = (pump-anchor)*SCALE
		ink.draw_circle(pos,8,Color("166556"))
		ink.draw_string(ThemeDB.fallback_font,pos+Vector2(-4,5),"F",HORIZONTAL_ALIGNMENT_LEFT,-1,14)

var pumps := {}
var buckets := {}

func remove_ways(id: String):
	for key in buckets[id]:
		grid[key] = grid[key].filter(func(seg): return seg[5]!=id)
		if grid[key].is_empty(): grid.erase(key)
	buckets.erase(id)
	anchor = Vector2.INF

func index_ways(id: String,ways: Array):
	anchor = Vector2.INF
	buckets[id] = {}
	for road in ways:
		var name_tag: String = road.name
		var ref: String = road.tags.get("ref","").replace(";"," / ")
		if ref and ref != name_tag:
			name_tag = ref if not name_tag else name_tag+"  ·  "+ref
		var major: bool = road.tags.highway in ["motorway","motorway_link","trunk","primary","secondary","trunk_link"]
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			if a == b: continue
			var segment := [a,b,road.width*.5,name_tag,major,id,road.tags]
			var lo := cell(a.min(b))
			var hi := cell(a.max(b))
			for x in range(lo.x,hi.x+1):
				for y in range(lo.y,hi.y+1):
					var bucket := Vector2i(x,y)
					if not grid.has(bucket): grid[bucket] = []
					grid[bucket].append(segment)
					if id: buckets[id][bucket] = true
