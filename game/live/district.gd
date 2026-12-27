extends Node3D

signal roads_added(id:String, ways:Array)
signal roads_removed(id:String)
const N := 16384.
const MIB := 1048576
var seattle := false
var chart
var external_start := false
var data := {"roads":[],"coverage":{"cells":[]},"origin":{},"tile_size":250}
var stream := {"grid":true,"required":{},"active":{}}
var terrain_grid := {"bounds":Rect2(-50000,-50000,100000,100000)}
var start_points := [Vector2.ZERO]
var driver
var settings: Dictionary
var home:Vector2i
var wanted:Vector2
var span:float
var start := Transform3D.IDENTITY
var ready_to_drive := false
var tiles := {}
var target:Vector2i
var job
var thread:Thread
var failure := ""
var failed := {}
var attempts := 0
var transferred := 0
var cancels := 0
var latency := 9.
var ahead := 0.
var cost := 0
var quality := 0
var auto_range := 530.
var next_quality := 0
var next_update := 0
var cache
var stats := []
var picture := ""
var texture:Texture2D
var requested := []
var preparing_drive := false
var route := PackedVector2Array()
var forced := Vector2.INF

func _init(options:Dictionary):
	settings = options.duplicate()
	var angle := deg_to_rad(float(options.lat))
	var tx:float = (options.lon+180.)/360.*N
	var ty := (1-asinh(tan(angle))/PI)*.5*N
	home = Vector2i(floori(tx),floori(ty))
	span = 40075016.68557849/N*cos(angle)
	wanted = Vector2(tx-home.x,ty-home.y)*span
	data.origin = {"mercator":true,"lon":home.x*360./N-180.,"lat":rad_to_deg(atan(sinh(PI*(1-2*home.y/N)))),"north_per_degree":111319.49,"east_per_degree":111319.49*cos(angle)}
	settings.span = span
	settings.version = ""
	quality = options.quality
	if "--offline-cache" in OS.get_cmdline_user_args() or "--prepared-only" in OS.get_cmdline_user_args(): settings.online = false
	cache = preload("res://highway_stream.gd").new()
	process_mode = Node.PROCESS_MODE_ALWAYS

func attach(frame,point:Vector2,outside:bool):
	chart = frame
	settings.chart = frame
	wanted = point
	home = chart.cell(point)
	span = chart.base(home+Vector2i.RIGHT).x-chart.base(home).x
	settings.span = span
	ready_to_drive = not outside
	external_start = outside

func base(key:Vector2i) -> Vector2:
	if chart: return chart.base(key)
	return Vector2(key-home)*span

func cell(p:Vector2) -> Vector2i:
	if chart: return chart.cell(p)
	return home+Vector2i((p/span).floor())

func spawn(_index:int) -> Transform3D:
	return start

func elevation(x:float,z:float) -> float:
	var p := Vector2(x,z)
	var k := cell(p)
	return tiles[k].surface.height(p-base(k)) if tiles.has(k) else 0.

func available(p:Vector2) -> bool:
	if not ready_to_drive: return false
	# Stop with the entire vehicle on the resident side, including corners.
	for v in [Vector2(-7,-7),Vector2(7,-7),Vector2(-7,7),Vector2(7,7)]:
		if chart and chart.installed(p+v): continue
		if not tiles.has(cell(p+v)): return false
	return true

func focus(point:Vector2,immediate:bool):
	if immediate:
		failed.clear()
		failure = ""
		forced = point
		next_update = 0

func choose_start(roads:Array) -> bool:
	var best := INF
	for road in roads:
		var a := Vector2(road.points[0][0],road.points[0][1])
		var b := Vector2(road.points[1][0],road.points[1][1])
		if a.distance_to(b)<8: continue
		var d := a.direction_to(b)
		var p := Geometry2D.get_closest_point_to_segment(wanted,a+d*3,b-d*3)
		if not Rect2(base(home),base(home+Vector2i.ONE)-base(home)).grow(-12).has_point(p): continue
		var distance := wanted.distance_to(p)+(45 if road.width<6 else 0)
		if distance>=best: continue
		best = distance
		if road.oneway==-1: d = -d
		elif road.oneway==0:
			if settings.get("reverse_start",false): d = -d
			p += Vector2(-d.y,d.x)*minf(1.6,maxf(0.,road.width*.5-1.2))
		start = Transform3D(Basis(Vector3.UP,atan2(-d.x,-d.y)),Vector3(p.x,elevation(p.x,p.y)+.66,p.y))
	return best<INF

func predicted(p:Vector2,velocity:Vector2) -> Array:
	var speed := velocity.length()
	var forward := velocity.normalized()
	ahead = clampf(135+speed*(latency+5.),180.,span*1.35)
	var end := p+forward*ahead
	# Give priority to exits reachable on the current road network, including
	# branches where the velocity ray alone would miss a tile.
	var exits := {}
	var active := cell(p)
	if speed>1 and tiles.has(active) and tiles[active].has("roads"):
		for road in tiles[active].get("border",tiles[active].roads):
			var a := Vector2(road.points[0][0],road.points[0][1])
			var b := Vector2(road.points[1][0],road.points[1][1])
			var d := a.direction_to(b)
			for endpoint in [a,b]:
				if p.distance_to(endpoint)>ahead or forward.dot(endpoint-p)<-25: continue
				var other := cell(endpoint+(d if endpoint==b else -d)*2.)
				if other!=active: exits[other] = true
	var keys := []
	var current := cell(p)
	var scores := {}
	for x in range(-2,3):
		for y in range(-2,3):
			var key := current+Vector2i(x,y)
			if tiles.has(key) or key.x<0 or key.y<0 or key.x>=N or key.y>=N: continue
			var corner := base(key)
			var hi := base(key+Vector2i.ONE)
			if chart and not chart.needed(key,p,ahead): continue
			var dist := p.distance_to(p.clamp(corner,hi))
			var near_end := end.distance_to(end.clamp(corner,hi))
			if dist>maxf(180.,ahead*.62) and near_end>ahead*.42 and not exits.has(key): continue
			keys.append(key)
			scores[key] = dist if dist<30 else dist+near_end*.7-(70 if exits.has(key) else 0)
	# Prioritize upcoming route bends, even if they leave the velocity ray.
	for point in route:
		if point.distance_to(p)>ahead: break
		var k := cell(point)
		if tiles.has(k) or (chart and chart.installed(point)): continue
		if not scores.has(k): keys.append(k)
		scores[k] = minf(scores.get(k,INF),point.distance_to(p)*.5)
	for k in requested:
		if not tiles.has(k) and not scores.has(k):
			keys.append(k)
			scores[k] = INF
	keys.sort_custom(func(a,b):return scores[a]<scores[b])
	return keys

func account_job():
	settings.transfer = maxi(0,settings.transfer-job.used)
	attempts += job.attempts
	transferred += job.used

func driver_point() -> Vector2:
	var p:Vector3 = driver.position-global_position
	return Vector2(p.x,p.z)

func _process(_delta:float):
	if thread and not thread.is_alive():
		var result:Dictionary = thread.wait_to_finish()
		thread = null
		account_job()
		if not job.stopped():
			if result.has("error"):
				failure = result.error
				failed[target] = failure
			else:
				mount(target,result)
		job = null
		next_update = 0
		return
	if preparing_drive: return
	if not driver or Time.get_ticks_msec()<next_update: return
	# A pending recovery can still expose the old pose for a frame. Do not
	# evict the tile just prepared for its destination.
	if "reset_pending" in driver and driver.reset_pending: return
	next_update = Time.get_ticks_msec()+150
	if quality==0 and Time.get_ticks_msec()>next_quality:
		next_quality = Time.get_ticks_msec()+2000
		var fps := Engine.get_frames_per_second()
		if fps>0:
			auto_range = clampf(auto_range+(70. if fps>=55 else (-100. if fps<42 else 0.)),240.,850.)
			set_quality(0)
	var p := driver_point() if ready_to_drive else wanted
	if forced.is_finite():
		if available(forced): forced = Vector2.INF
		else: p = forced
	var v := Vector2(driver.linear_velocity.x,driver.linear_velocity.z)
	if ready_to_drive and driver_point()==Vector2.ZERO and (not chart or external_start): return
	if not ready_to_drive and tiles.has(home): return
	if tiles.has(cell(p)):
		var year := int(tiles[cell(p)].year)
		picture = "NAIP %d"%year if year else "Vectors"
	var keys := predicted(p,v) if ready_to_drive else ([] if tiles.has(home) else [home])
	if thread:
		if target not in keys and not job.stopped():
			job.cancel()
			cancels += 1
		return
	for key in tiles.keys():
		if p.distance_to(base(key)+Vector2.ONE*span*.5)>span*2.2 and cell(driver_point())!=key:
			retire(key)
	failure = ""
	for key in keys:
		if failed.has(key):
			if not failure: failure = failed[key]
			continue
		target = key
		job = preload("res://live/job.gd").new()
		job.stream = cache
		thread = Thread.new()
		if thread.start(job.run.bind(key,settings.duplicate(),base(key)))!=OK:
			failure = "Cannot start worker"
			failed[key] = failure
			thread = null
		break

func retire(key:Vector2i):
	cost -= tiles[key].cost
	tiles[key].node.queue_free()
	tiles.erase(key)
	roads_removed.emit(str(key))

func mount(key:Vector2i,tile:Dictionary):
	var begin := Time.get_ticks_usec()
	if cost+tile.cost>settings.memory and driver:
		var car_at := driver_point()
		var old := tiles.keys()
		old.sort_custom(func(a,b):return car_at.distance_to(base(a)+Vector2.ONE*span*.5)>car_at.distance_to(base(b)+Vector2.ONE*span*.5))
		for other in old:
			if cost+tile.cost<=settings.memory: break
			if not Rect2(base(other),Vector2.ONE*span).grow(maxf(180.,ahead)).has_point(car_at):
				retire(other)
	if cost+tile.cost>settings.memory:
		failure = "Increase scenery memory"
		failed[key] = failure
		return
	if tile.has("arrays"): preload("res://live/mesh.gd").publish(tile)
	var root := Node3D.new()
	root.position = Vector3(base(key).x,0,base(key).y)
	var materials := {}
	tile.decor = []
	for layer in tile.meshes:
		var kind:String = layer.get_slice("_",0)
		var instance := MeshInstance3D.new()
		instance.name = layer if materials.has(kind) else kind
		instance.mesh = tile.meshes[layer]
		if not texture:
			var noise := FastNoiseLite.new()
			noise.frequency = .18
			var image := noise.get_seamless_image(256,256)
			image.generate_mipmaps()
			texture = ImageTexture.create_from_image(image)
		if not materials.has(kind):
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://live/exterior.gdshader")
			mat.set_shader_parameter("grain",texture)
			mat.set_shader_parameter("layer",["ground","asphalt","walls","paint","detail","furniture","water"].find(kind))
			materials[kind] = mat
		instance.material_override = materials[kind]
		if kind in ["detail","furniture"]:
			instance.visibility_range_end_margin = 85 if kind=="detail" else 65
			instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			tile.decor.append(instance)
		root.add_child(instance)
		if layer in ["asphalt","ground","walls"]:
			var body := StaticBody3D.new()
			body.set_meta("surface","dirt" if layer=="ground" else "asphalt")
			var shape := CollisionShape3D.new()
			shape.shape = tile.shapes[layer]
			body.add_child(shape)
			instance.add_child(body)
	add_child(root)
	tile.border = []
	var inside := Rect2(base(key),base(key+Vector2i.ONE)-base(key)).grow(-2.)
	for road in tile.roads:
		for point in road.points:
			if not inside.has_point(Vector2(point[0],point[1])):
				tile.border.append(road)
				break
	tile.object = job.object if job else {}
	tiles[key] = tile
	tile.node = root
	cost += tile.cost
	settings.version = tile.version
	set_quality(quality)
	roads_added.emit(str(key),tile.roads)
	if not ready_to_drive and key==home:
		ready_to_drive = choose_start(tile.roads)
		if not ready_to_drive: failure = "No road here. Choose other coordinates."
	var elapsed := (Time.get_ticks_usec()-begin)*.001
	var elapsed_s:float = (tile.source_ms+tile.build_ms+elapsed)*.001
	if not tile.hits: latency = maxf(elapsed_s,latency*.8)
	stats.append([key,tile.year,tile.source_ms,tile.build_ms,elapsed,tile.hits,cost,transferred,ahead])
	if stats.size()>64: stats.pop_front()
	print("WORLD ",stats.back())
	if ready_to_drive and not failed: failure = ""

func set_quality(value:int):
	quality = value
	for tile in tiles.values():
		var walls = tile.node.get_node_or_null("walls")
		if walls: walls.material_override.set_shader_parameter("reach",1. if "--no-enhancements" in OS.get_cmdline_user_args() else [auto_range,210.,950.][quality])
		for node in tile.get("decor",[]):
			node.visibility_range_end = [auto_range,210.,950.][quality]
			node.visible = not "--no-enhancements" in OS.get_cmdline_user_args()

func close():
	if thread:
		job.cancel()
		thread.wait_to_finish()
		account_job()
		thread = null
		job = null

func _exit_tree():
	close()
