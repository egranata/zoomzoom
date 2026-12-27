extends Node3D

const Landmarks = preload("res://landmarks.gd")
var stream: RefCounted
var elko := false
var sagebrush

var seattle := false
var extension
var enhanced := not OS.get_cmdline_user_args().has("--no-enhancements")
const LOCAL_MODELS = {Vector2i(11,-19): "coffee", Vector2i(14,-18): "crossings"}

func _init(nevada := false, sound := false):
	seattle = sound
	elko = nevada
	stream = preload("res://highway_stream.gd").new(nevada,seattle)

signal roads_added(id: String, ways: Array)
signal roads_removed(id: String)

func available(p: Vector2) -> bool:
	if extension and not extension.available(p): return false
	return stream.available(p)

func extend(place:Dictionary,options:Dictionary,outside:bool):
	var geo = preload("res://places/geo.gd")
	var chart = preload("res://places/chart.gd").new(200 if seattle else (100 if stream.grid else 0),terrain_grid)
	var opts := options.duplicate()
	opts.merge(place)
	extension = preload("res://live/district.gd").new(opts)
	extension.attach(chart,geo.project(data.origin,place),outside)
	extension.roads_added.connect(func(id,ways): roads_added.emit("live"+id,ways))
	extension.roads_removed.connect(func(id): roads_removed.emit("live"+id))
	add_child(extension)

func _exit_tree():
	stream.close()

func mount(id: String, pack: Dictionary):
	roads.inject_chunk(id,pack)
	index_roads(pack.roads,id)
	roads_added.emit(id,pack.roads)
	for tile in pack.tiles:
		var k := Vector2i(tile.x,tile.z)
		catalog[k] = tile
		unbuilt[k] = tile

func unmount(id: String, pack: Dictionary):
	roads.retire_chunk(id)
	roads_removed.emit(id)
	for key in edge_keys[id]:
		road_edges[key] = road_edges[key].filter(func(e): return e[2]!=id)
		if road_edges[key].is_empty(): road_edges.erase(key)
	edge_keys.erase(id)
	for tile in pack.tiles:
		var k := Vector2i(tile.x,tile.z)
		catalog.erase(k)
		unbuilt.erase(k)

var edge_keys := {}
var driver: Node3D
var forest := preload("res://trees.gd").new()
var unbuilt := {}
var catalog := {}
var resident := {}
var tile_root: Node3D
var pressure_until := 0
var next_check := 0
var terrain_grid := preload("res://terrain_grid.gd").new()
var terrain_bodies := {}
const NEW_STARTS = {
	"limits":[Vector2(-965.237,491.348),Vector2(.90691032,-.42132371),"812646226"],
	"crossings":[Vector2(3592.664,-4223.136),Vector2(.40912,-.91248),"1223093354"],
	"coffee":[Vector2(2818,-4608.04),Vector2(-.99998,-.00626),"5774779"]
}
var pending := []
var tile_offsets := {}
var tile_usec := PackedInt64Array()
var partial_usec := {}
var last_focus := Vector2(INF,INF)
var data: Dictionary
var roads: Node3D
var valley: Dictionary
var places: Dictionary
var parking := preload("res://parking.gd").new()
var road_edges := {}
var facade := ShaderMaterial.new()
var ground := ShaderMaterial.new()
var grade: Vector2
var pumps := {}
var structures := SurfaceTool.new()
var details := SurfaceTool.new()
var start_points := [Vector2(-165.395,90.628),Vector2(159.209,-85.336),Vector2(-5.598,-168.696),Vector2(2.84,183.214)]
var directions := [Vector2(.89016,-.45566),Vector2(-.8849,.46575),Vector2(.02285,.99974),Vector2(.00699,-.99998)]
const NAMES := ["Brooks NE", "Brooks SW", "Reserve S", "Reserve N"]

func elevation(x: float,z: float) -> float:
	if extension and not Rect2(terrain_grid.bounds).has_point(Vector2(x,z)): return extension.elevation(x,z)
	if not stream.grid and (maxf(absf(x),absf(z)) <= 740.0 or terrain_grid.city.is_empty()):
		return grade.dot(Vector2(x,z))
	return terrain_grid.at(x,z)

var custom_start := {}
var saved_start

func locate(place:Dictionary,reverse_start:=false) -> bool:
	var geo = preload("res://places/geo.gd")
	var p:Vector2 = geo.project(data.origin,place)
	focus(p,true)
	var ways:Array = data.roads.duplicate()
	for band in stream.active.values(): ways.append_array(band.roads)
	custom_start = geo.nearby(ways,p,240.,reverse_start)
	return not custom_start.is_empty()

func spawn(index: int) -> Transform3D:
	if saved_start!=null:
		focus(Vector2(saved_start.origin.x,saved_start.origin.z),true)
		return saved_start
	if extension and extension.external_start:
		if extension.ready_to_drive: focus(Vector2(extension.start.origin.x,extension.start.origin.z),true)
		return extension.start
	if custom_start:
		var at:Vector2 = custom_start.point
		var axis:Vector2 = custom_start.direction
		focus(at,true)
		return Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),Vector3(at.x,roads.deck_height(at,custom_start.road)+.55,at.y))
	var p: Vector2 = start_points[index]
	var d: Vector2 = directions[index]
	focus(p,true)
	var y := elevation(p.x,p.y)
	if stream.grid:
		y = roads.deck_height(p,data.spawns[index].road)
	elif index>=4:
		var road: String = data.spawns[index-4].road if index<9 else (NEW_STARTS.values()[index-9][2] if index<12 else stream.manifest.spawns[index-12].road)
		y = roads.deck_height(p,road)
	return Transform3D(Basis(Vector3.UP,atan2(-d.x,-d.y)),Vector3(p.x,y+.55,p.y))

func _ready() -> void:
	facade.shader = load("res://facade.gdshader")
	if stream.grid:
		start_points.clear()
		directions.clear()
		data = {"region":"seattle" if seattle else "elko","origin":stream.manifest.origin,"coverage":{"cells":[]},
			"roads":[],"junctions":[],"connectors":[],"tiles":[],"tile_size":250,"spawns":stream.manifest.spawns}
		terrain_grid.configure({},stream.source_root+"terrain.bin",stream.manifest.terrain)
		if seattle:
			terrain_grid.cuts.configure(stream.manifest.get("cuts",[]))
			ground.shader = load("res://sound.gdshader")
			var aerial = load("res://art/slu.jpg")
			ground.set_shader_parameter("aerial",aerial)
			facade.set_shader_parameter("aerial",aerial)
			ground.set_shader_parameter("cover",load("res://art/seattle_cover.png"))
			var bay = load("res://art/elliott.jpg")
			ground.set_shader_parameter("bay",bay)
			facade.set_shader_parameter("bay",bay)
			facade.set_shader_parameter("sky_photo",load("res://art/clouds.hdr"))
			if enhanced:
				var icons = preload("res://seattle_icons.gd").new()
				add_child(icons)
				icons.assemble(self)
		else:
			ground.shader = load("res://basin.gdshader")
			ground.set_shader_parameter("land",load("res://art/elko_cover.png"))
			sagebrush = preload("res://sagebrush.gd").new()
		for extra in data.spawns:
			start_points.append(Vector2(extra.point[0],extra.point[1]))
			directions.append(Vector2(extra.direction[0],extra.direction[1]))
	else:
		data = JSON.parse_string(FileAccess.get_file_as_string("res://city.json"))
		for extra in data.spawns:
			start_points.append(Vector2(extra.point[0],extra.point[1]))
			directions.append(Vector2(extra.direction[0],extra.direction[1]))
		for start in NEW_STARTS.values():
			start_points.append(start[0])
			directions.append(start[1])
		for extra in stream.manifest.spawns:
			start_points.append(Vector2(extra.point[0],extra.point[1]))
			directions.append(Vector2(extra.direction[0],extra.direction[1]))
		valley = JSON.parse_string(FileAccess.get_file_as_string("res://valley.json"))
		grade = Vector2(valley.grade[0],valley.grade[1])
		places = JSON.parse_string(FileAccess.get_file_as_string("res://city_places.json"))
		ground.shader = load("res://valley.gdshader")
		for area in ["brooks","south","lolo","downtown","region"]:
			if not ResourceLoader.exists("res://art/"+area+".jpg"): continue
			ground.set_shader_parameter(area,load("res://art/"+area+".jpg"))
	index_roads(data.roads)
	add_child(parking)
	if not stream.grid: landscape()
	roads = load("res://roads.gd").new()
	add_child(roads)
	roads.build(data,elevation)
	add_child(forest)
	for tile in data.tiles:
		var key := Vector2i(tile.x,tile.z)
		if not stream.required.has(key): unbuilt[key] = tile
	catalog = unbuilt.duplicate()

func _evict(pos: Vector2, radius: float) -> void:
	for key in resident.keys():
		if tile_center(key).distance_to(pos)<=radius: continue
		var node: Node3D = resident[key]
		remove_child(node)
		node.queue_free()
		resident.erase(key)
		tile_offsets.erase(key)
		partial_usec.erase(key)
		unbuilt[key] = catalog[key]

func trim_memory() -> void:
	if not last_focus.is_finite(): return
	pressure_until = Time.get_ticks_msec()+15000
	_evict(last_focus,750)
	roads.evict_far(last_focus,750)
	pending = pending.filter(func(k): return tile_center(k).distance_to(last_focus)<=750)

func _notification(what: int) -> void:
	if what==NOTIFICATION_OS_MEMORY_WARNING and is_node_ready(): trim_memory()

func _terrain_focus(pos: Vector2) -> void:
	terrain_grid.focus(self,pos,ground,terrain_bodies)

func tile_center(key: Vector2i) -> Vector2:
	return (Vector2(key)+Vector2(.5,.5))*float(data.tile_size)

func focus(pos: Vector2, immediate := false) -> void:
	if not immediate and last_focus.distance_squared_to(pos)<4225: return
	last_focus = pos
	var low := Time.get_ticks_msec()<pressure_until
	_terrain_focus(pos)
	_evict(pos,750 if low else 1650)
	stream.update(self,pos,immediate)
	roads.update_focus(pos)
	if low: roads.evict_far(pos,750)
	pending.clear()
	var center := Vector2i((pos/float(data.tile_size)).floor())
	for x in range(center.x-5,center.x+6):
		for z in range(center.y-5,center.y+6):
			var k := Vector2i(x,z)
			if not unbuilt.has(k): continue
			var distance := tile_center(k).distance_to(pos)
			if distance< (405 if immediate else 315): build_tile(k)
			elif distance<(750 if low else 1180): pending.append(k)
	pending.sort_custom(func(a,b): return tile_center(a).distance_squared_to(pos)>tile_center(b).distance_squared_to(pos))

func _process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec()+2000
	if not is_instance_valid(driver) or not driver.is_inside_tree(): return
	if driver.get("reset_pending"): return
	focus(Vector2(driver.position.x-position.x,driver.position.z-position.z))
	var now := Time.get_ticks_msec()
	if now>=next_check:
		next_check = now+2500
		var available: int = OS.get_memory_info().get("available",-1)
		if available>0 and available<805306368: trim_memory()
		elif pressure_until>0 and now>=pressure_until:
			pressure_until = 0
			last_focus = Vector2(INF,INF)
	while pending and Time.get_ticks_usec()<deadline:
		var key: Vector2i = pending.back()
		build_chunk(key)
		if not unbuilt.has(key): pending.pop_back()

func build_tile(key: Vector2i) -> void:
	while unbuilt.has(key): build_chunk(key)

# Slice dense blocks in fixed order. Reprioritizing or teleporting never
# discards committed geometry or leaves a partially filled SurfaceTool.
func build_chunk(key: Vector2i) -> void:
	var start := Time.get_ticks_usec() if stream.profiling else 0
	_build_chunk(key)
	if stream.profiling:
		var elapsed: int = partial_usec.get(key,0)+Time.get_ticks_usec()-start
		if unbuilt.has(key):
			partial_usec[key] = elapsed
		else:
			tile_usec.append(elapsed)
			partial_usec.erase(key)

func _build_chunk(key: Vector2i) -> void:
	if not resident.has(key):
		var node := Node3D.new()
		node.name = "Tile_%d_%d" % [key.x,key.y]
		resident[key] = node
		add_child(node)
	tile_root = resident[key]
	var tile: Dictionary = unbuilt[key]
	var offset: int = tile_offsets.get(key,0)
	var suffix := "_%d_%d" % [tile.x,tile.z]
	var batch := suffix if not offset else suffix+"_"+str(offset)
	structures = SurfaceTool.new()
	details = SurfaceTool.new()
	structures.begin(Mesh.PRIMITIVE_TRIANGLES)
	details.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = tile.buildings.size()
	var total: int = count+tile.parking.size()
	var stop := mini(offset+12,count) if offset<count else mini(offset+3,total)
	for i in range(offset,stop):
		if i<count: extrude(tile.buildings[i] if tile.has("band") else data.buildings[int(tile.buildings[i])],false)
		else: extrude(tile.parking[i-count] if tile.has("band") else data.parking[int(tile.parking[i-count])],true)
	finish(structures,"Buildings"+batch,true)
	finish(details,"Windows"+batch)
	parking.flush(tile_root)
	if stop<total:
		tile_offsets[key] = stop
		return
	tile_offsets.erase(key)
	unbuilt.erase(key)
	if elko and count==0 and not tile.parking:
		sagebrush.scatter(self,key,tile_root)
	if tile.trees: forest.build(tile.trees,suffix,tile_root)
	if enhanced and not stream.grid and key==Vector2i(-4,1): city_sign()
	if enhanced and not stream.grid and LOCAL_MODELS.has(key):
		var local = load("res://local_landmarks.gd").new()
		tile_root.add_child(local)
		local.build(self,LOCAL_MODELS[key])
	tile_root = null

func tri(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	st.set_color(tint)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	tri(st,a,b,c,tint)
	tri(st,c,d,a,tint)

func finish(st: SurfaceTool,title: String,solid := false) -> void:
	var arrays := st.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null: return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .92
	st.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = title
	mesh.mesh = st.commit()
	mesh.visibility_range_end = 950 if title.begins_with("Windows") else 1550
	mesh.visibility_range_end_margin = 80
	mesh.material_override = mat
	if title.begins_with("Buildings"): mesh.material_override = facade
	tile_root.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.name = title+"Collision"
		var shape := CollisionShape3D.new()
		var surface: ConcavePolygonShape3D = mesh.mesh.create_trimesh_shape()
		surface.backface_collision = true
		shape.shape = surface
		body.add_child(shape)
		tile_root.add_child(body)

func landscape() -> void:
	terrain_grid.configure(valley.corridor)

func panel(a: Vector3, b: Vector3, down: float, tone: Color) -> void:
	quad(details,a,b,b-Vector3.UP*down,a-Vector3.UP*down,tone)

func lettering(words: String, pos: Vector3, normal: Vector3, span: float, size: float, tone: Color) -> void:
	var sign := Label3D.new()
	sign.text = words.to_upper()
	sign.font_size = 64
	sign.outline_size = 3
	sign.pixel_size = minf(size/64.,span/(maxi(1,words.length())*51.))
	sign.modulate = tone
	sign.position = pos
	sign.basis = Basis.looking_at(-normal)
	sign.visibility_range_end = 175
	tile_root.add_child(sign)

func canopy(top: PackedVector3Array,center: Vector3,brand: String) -> void:
	var length := 0.0
	var long_axis := Vector3.ZERO
	var red := Color("b92220")
	for i in top.size():
		var a := top[i-1]
		var b := top[i]
		var span := a.distance_to(b)
		if span>length:
			long_axis = a.direction_to(b)
			length = span
		var outward := center.direction_to((a+b)*.5)
		var normal := a.direction_to(b).cross(Vector3.UP)
		if normal.dot(outward)<0: normal = -normal
		panel(a,b,.94,Color("fff7df"))
		panel(a+normal*.01,b+normal*.01,.17,red)
		panel(a+normal*.01-Vector3.UP*.86,b+normal*.01-Vector3.UP*.86,.12,red)
		lettering(brand,(a+b)*.5+normal*.055-Vector3.UP*.52,normal,span*.8,.63,red)
		tri(details,a-Vector3.UP*.94,b-Vector3.UP*.94,center-Vector3.UP*.94,Color("d7ccae"))
	var count := maxi(2,int(length/7.2))
	for i in count:
		var point := center+long_axis*length*((i+.5)/count-.5)
		var base := elevation(point.x,point.z)
		var h := point.y-base
		for spec in [[Vector3(.41,h,.41),h*.5,Color("cccccb")],[Vector3(1.45,.92,.68),.45,red],[Vector3(1.35,1.,.67),1.4,Color("323b42")],[Vector3(1.5,.16,.72),2.,Color.WHITE]]:
			var block := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = spec[0]
			block.mesh = shape
			var mat := StandardMaterial3D.new()
			mat.albedo_color = spec[2]
			block.material_override = mat
			block.position = Vector3(point.x,base+spec[1],point.z)
			block.rotation.y = atan2(-long_axis.z,long_axis.x)
			block.visibility_range_end = 240
			tile_root.add_child(block)
		var island := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.45,2.1,.7)
		col.shape = box
		island.position = Vector3(point.x,base+1.,point.z)
		island.rotation.y = atan2(-long_axis.z,long_axis.x)
		island.add_child(col)
		tile_root.add_child(island)

const Clearance = preload("res://seattle_clearance.gd")
func extrude(item: Dictionary,lot: bool) -> void:
	if enhanced and not lot and item.id=="822785942": return
	if seattle and enhanced and not lot and item.id in ["12903132","166910699"]: return
	var footprint := PackedVector2Array()
	var top := PackedVector3Array()
	var roof := -INF
	var center := Vector3.ZERO
	for point in item.points:
		var p := Vector2(point[0],point[1])
		if seattle and not lot and Clearance.ALLEYS.has(item.id):
			p = Clearance.wall(roads,item.id,p)
		footprint.append(p)
		center += Vector3(p.x,0,p.y)
		roof = maxf(roof,elevation(p.x,p.y))
	center /= footprint.size()
	var ids := Geometry2D.triangulate_polygon(footprint)
	if ids.is_empty(): return
	if seattle and lot and item.id in ["374783441","374784952","296601678","159100722"]:
		preload("res://forecourts.gd").pave(self,footprint)
		parking_stripes(footprint)
		return
	var place: Dictionary = {} if lot else places.get(item.id,{})
	if stream.grid and not lot: place = item.tags
	var kind: String = place.get("type","")
	var business: String = place.get("name","")
	var seed_id := absi(hash(item.id))
	var home: bool = not lot and (kind=="residential" or item.tags.get("building","") in ["house","apartments","residential","detached"])
	var h := float(place.get("height",item.get("height",0)))
	var accent := Color(["803126","263e37","233853","873d22","42302a"][seed_id%5])
	var paint := Color(["bdb8a6","99664e","c6b698","dfd4ba","885845","b8afa0"][seed_id%6])
	var cap := Color("737579") if lot else paint.darkened(.47)
	var pitched: bool = home or kind in ["restaurant","casino"]
	match item.id if enhanced else "":
		"750627752":
			paint = Color("875333")
			cap = Color("61483c")
			accent = Color("472f23")
			pitched = true
		"750627757":
			accent = Color("a02420")
			paint = Color("c9c2b2")
		"1226018244":
			accent = Color("962123")
			paint = Color("d1be96")
		"1226018243":
			accent = Color("302538")
			paint = Color("ad7f66")
		"810645183":
			paint = Color("b87a5b")
			accent = Color("82301b")
			cap = Color("b25230")
		"538398081":
			paint = Color("9f5841")
			accent = Color("193c48")
			cap = Color("2a5963")
		"810645179":
			h = 10.2
			paint = Color("e0c497")
			pitched = true
			cap = Color("664338")
		"538398079":
			accent = Color("4c2d20")
			paint = Color("bc996c")
			pitched = true
		"810645195":
			paint = Color("eeebe2")
			accent = Color("cd3f21")
	# The historic commercial blocks use narrower sash windows above shops.
	var core := Vector2(center.x-3460,center.z+3960).rotated(-.39)
	var historic: bool = not stream.grid and absf(core.x)<285 and absf(core.y)<320 and not home and not lot and h>=5.2 and kind!="industrial"
	if elko:
		historic = Vector2(center.x,center.z).length()<330 and not home and not lot and h>=5.2
		# OSM footprints anchor inferred downtown storefront materials.
		match item.id:
			"273422367": accent = Color("773c2e")
			"1036489182": accent = Color("2e5c56")
			"1308337998":
				h = 13.5
				accent = Color("65513b")
			"534609812": accent = Color("9c252a")
	if historic:
		if not stream.grid and place.get("height_source","estimate")=="estimate" and h<=6.5:
			h = [8.4,8.8,11.8,12.4,15.6][seed_id%5]
		paint = Color(["904735","a05540","c7ae88","8c5d46","b77251","d1b99a"][seed_id%6])
		if not elko: accent = Color(["2e4338","612a22","343840","183837"][seed_id%4])
		pitched = false
	if enhanced and item.id in Landmarks.STYLES:
		var style: Array = Landmarks.STYLES[item.id]
		business = style[0]
		h = style[1]
		paint = Color(style[2])
		accent = Color(style[3])
		pitched = item.id=="671009338"
	var model: String = item.get("model","") if enhanced else ""
	if model:
		business = ""
		paint = Color("d2cdbc") if model=="armory" else Color("8e4028")
		h = 11.5 if model=="armory" else 6.2
		pitched = false
	var urban := seattle and enhanced and not lot and not model and (
		Rect2(-1100,-325,1480,995).has_point(Vector2(center.x,center.z)) or
		Rect2(-680,1460,530,735).has_point(Vector2(center.x,center.z)))
	var tower: bool = item.has("tower")
	if urban:
		# Separate storefront podiums, masonry lofts and glazed towers.
		# OSM component ways above podiums share their ground plan.
		if item.id=="161587742":
			h = 10.2
			business = "MoPOP"
		if home and h>=10: pitched = false
		accent = Color(["265053","354251","694334","274356","91372a"][seed_id%5])
		if business.begins_with("Amazon.com "): business = business.trim_prefix("Amazon.com ")
	var glass: bool = seattle and not lot and (h>=18 and not home or urban and (h>=24 or item.id=="161587742"))
	if glass: paint = Color(["718188","acb5b7","56626a"][seed_id%3])
	if urban and glass: paint = Color(["497079","71808b","345766","657475","879698"][seed_id%5])
	roof += h
	center.y = roof
	for p in footprint:
		top.append(Vector3(p.x,elevation(p.x,p.y)-.047 if lot else roof,p.y))
	if model=="armory": Landmarks.new(self,details).armory(roof)
	if model=="boats": Landmarks.new(self,details).boathouse(roof)
	if enhanced and not lot and item.id=="824379739":
		Landmarks.new(self,details).pavilion(top,center)
		return
	if enhanced and not lot and item.id in Landmarks.STYLES:
		Landmarks.new(self,details).decorate(item.id,top,center,h)
	# Only low, flat roofs are reliable aerial targets. Tall buildings can
	# lean out of their own footprints in overhead imagery.
	var photo_roof := seattle and not lot and not pitched and h<26 and model.is_empty()
	structures.set_uv2(Vector2(0,7) if photo_roof else Vector2.ZERO)
	structures.set_uv(Vector2.ZERO)
	for j in range(0,ids.size(),3):
		tri(structures,top[ids[j]],top[ids[j+1]],top[ids[j+2]],cap)
	if lot:
		parking_stripes(footprint)
		return
	if preload("res://forecourts.gd").build(self,item,top,center): return
	if enhanced and item.id in ["1226018240","1226018241","1226018270","1226018271"]:
		canopy(top,center,business)
		return
	var clockwise := Geometry2D.is_polygon_clockwise(footprint)
	var sign_width := 0.0
	var sign_normal := Vector3.ZERO
	var sign_location := Vector3.ZERO
	var score := 0.0
	var front := Vector3.ZERO
	var shop: bool = elko and historic and h<12 and not place.has("amenity") and place.get("building","") in ["yes","retail","commercial","hotel"]
	if business or shop:
		front = frontage(center)
	var blank: bool = kind in ["industrial","canopy"] or item.tags.get("building","") in ["garage","shed","garages"]
	for i in top.size():
		var a := top[i-1]
		var b := top[i]
		var u := (b-a).normalized()
		var up := Vector3.UP
		var length := a.distance_to(b)
		if length < .01: continue
		var normal := u.cross(up)
		var middle := (a+b)*.5
		if not clockwise: normal = -normal
		if enhanced and item.id=="810645183" and normal.z>.7 and length>12:
			lettering("Montana Lil's Casino",middle+normal*.22-up*1.05,normal,length*.86,1.1,Color("fff1bd"))
		var weight := minf(length,30.)*(1.0+normal.dot(front))
		if historic and length>3:
			weight = 15.0+normal.dot(front)*10.+minf(length,12.)*.22
		if weight>score:
			score = weight
			sign_width = length
			sign_location = middle
			sign_normal = normal
		var columns := maxf(1,roundf(length/(3.2 if home or historic else 4.5)))
		var bottom := minf(roof-h-2,minf(elevation(a.x,a.z),elevation(b.x,b.z))-1)
		if tower: bottom = roof-h+4.5
		if seattle and stream.manifest.has("cuts") and item.id in ["13866261","223565734"]:
			bottom = roof-h+5.4
		if urban and length>4. and not blank:
			var stone := Color("c0bcb1") if not glass else Color("6e8288")
			var rim := normal*.23
			panel(a+rim,b+rim,.38,stone)
			quad(details,a,b,b+rim,a+rim,stone)
			if glass:
				columns = maxf(1,roundf(length/2.25))
				for bay in range(0,int(columns),3):
					var anchor := a.lerp(b,bay/columns)
					var fin := anchor+normal*.39
					panel(anchor,fin,h,stone.darkened(.23))
					panel(fin,fin+u*.16,h,stone.lightened(.24))
			if not tower and length>=7 and h>5:
				var grade := elevation(middle.x,middle.z)
				var canopy_top := minf(roof-.6,grade+4.15)
				var l := Vector3(a.x,canopy_top,a.z)+normal*.06
				var r := Vector3(b.x,canopy_top,b.z)+normal*.06
				var overhang := normal*(1.45 if glass else .72)
				quad(details,l,r,r+overhang,l+overhang,Color("5b7378"))
				panel(l+overhang,r+overhang,.19,accent)
				var bays := maxi(2,roundi(length/4))
				for k in bays:
					var pier := l.lerp(r,float(k)/bays)
					panel(pier,pier+u*.28,canopy_top-bottom,stone)
					panel(pier,pier+u*(length/bays),.54,accent)
		var fall := roof-bottom
		structures.set_color(paint)
		var style := 6 if glass else 3 if blank or length<1.5 else (1 if home else (5 if shop else (4 if historic else 2)))
		if urban and length>1.5 and not blank: style = 8 if glass else 9
		structures.set_uv2(Vector2(h,style))
		for uv in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(1,1),Vector2(0,1),Vector2(0,0)]:
			structures.set_uv(Vector2(uv.x*columns,h-uv.y*fall))
			structures.add_vertex(a.lerp(b,uv.x)-up*uv.y*fall)
		if pitched and h<14:
			var peak := center
			peak.y = roof+(1.9 if home else 2.35)
			tri(details,a,b,peak,cap)
		if historic and length>2:
			for drop in [.25,h-4.0]:
				var step_down: Vector3 = up*drop
				var outer := normal*.31
				quad(details,a-step_down,b-step_down,b+outer-step_down,a+outer-step_down,Color("d6be9c"))
				panel(a+outer-step_down,b+outer-step_down,.27,Color("c5ad89"))
		if business and not shop and length>3:
			var face := normal*.075
			panel(a+face,b+face,.38,accent)
			if h<10:
				panel(a+face-up*.43,b+face-up*.43,1.29,accent)
			panel(a+face-up*(h-.54),b+face-up*(h-.54),.55,paint.darkened(.52))
	if urban and not tower and sign_width>=6 and h>5.5 and not blank:
		var storefront := sign_location+sign_normal*.12
		storefront.y = elevation(storefront.x,storefront.z)
		if business:
			lettering(business,storefront+Vector3.UP*3.85,sign_normal,sign_width*.83,.60,Color("fff1cf"))
		var right := sign_normal.cross(Vector3.UP)
		var door_top := storefront+Vector3.UP*2.94
		panel(door_top-right*1.56,door_top+right*1.56,3.02,Color("1f292a"))
		for side in [-1,1]:
			var d: Vector3 = right*side
			panel(door_top+d*.06+sign_normal*.03,door_top+d*1.46+sign_normal*.03,2.75,Color("43616a"))
			var knob := door_top+d*.22+sign_normal*.06-Vector3.UP*1.46
			panel(knob,knob+d*.044,.52,Color("dcdcd9"))
		return
	if shop and sign_width>=4 and sign_normal.dot(front)>.45:
		shopfront(sign_location-Vector3.UP*h,sign_normal,sign_width,accent,seed_id,business)
		return
	if sign_width<3 or business.is_empty(): return
	var side := sign_normal.cross(Vector3.UP)
	var base := sign_location-Vector3.UP*h
	var band := sign_location+sign_normal*.15-Vector3.UP*(h-3.38 if historic and h>7 else 1.04)
	if h>=10 or historic:
		var trim := side*minf(sign_width*.5,12)
		panel(band-trim+Vector3.UP*.89,band+trim+Vector3.UP*.89,1.75,accent)
	lettering(business,band+sign_normal*.06,sign_normal,sign_width*.93,1.20,Color("fff1c5"))
	# Separate street-level glass doors, lintel and projecting awning.
	var door := base + sign_normal*.18 + Vector3.UP*2.7
	panel(door-side*1.42,door+side*1.42,2.77,Color("242c30"))
	for direction in [-1.,1.]:
		var edge: Vector3 = door+side*direction*1.24+sign_normal*.03-Vector3.UP*.2
		panel(edge,door+side*direction*.065+sign_normal*.03-Vector3.UP*.2,2.27,Color("53727c"))
	var over := door+Vector3.UP*.55
	var lip := over+sign_normal*1.42-Vector3.UP*.38
	var extent := side*minf(3.4,sign_width*.49)
	quad(details,over-extent,over+extent,lip+extent,lip-extent,accent)
	panel(lip-extent,lip+extent,.23,accent)

# Render the shopfront in the existing tile's detail batch. The mapped
# footprint remains the collision boundary, including under the canopy.
func shopfront(base: Vector3, normal: Vector3, width: float, accent: Color, seed_id: int, business: String):
	var side := normal.cross(Vector3.UP)
	var up := Vector3.UP
	var span := side*(width*.5-.06)
	var stone := Color("ceb999")
	var iron := Color("252e30")
	var beam := base+up*4.04+normal*.13
	panel(beam-span,beam+span,1.02,accent)
	panel(beam-span+normal*.02,beam+span+normal*.02,.085,stone)
	var nameplate := business
	if nameplate.is_empty():
		nameplate = ["CAFÉ","BOOKS","WESTERN WEAR","ANTIQUES","BARBER","GALLERY"][seed_id%6]
	lettering(nameplate,beam-up*.49+normal*.04,normal,width*.82,.72,Color("ffebc0"))
	var shade_base := beam-up*1.02
	var bays := maxi(2,roundi(width/3.2))
	for i in bays+1:
		var along := span*(2.*i/bays-1.)
		if along.length()<1.: continue
		var post := shade_base+along+normal*.04
		panel(post-side*.11,post+side*.11,3.36,stone)
		post += normal*.025
		panel(post-side*.16,post+side*.16,.28,stone.lightened(.2))
	var door := base+up*2.67+normal*.09
	panel(door-side*.85,door+side*.85,3.,iron)
	for sign_dir in [-1.,1.]:
		var offset: Vector3 = side*sign_dir
		var glass := door-up*.13+normal*.025
		panel(glass+offset*.055,glass+offset*.74,2.16,Color("38515b"))
		var handle := glass+offset*.14+normal*.025-up*.91
		panel(handle,handle+offset*.042,.48,stone)
	var shade := shade_base
	var lip := shade+normal*1.55-up*.39
	var stripes := ceili(width/.36)
	for i in stripes:
		var left := span*(2.*i/stripes-1.)
		var right := span*(2.*(i+1)/stripes-1.)
		var fabric := Color("e8d8b6") if seed_id%3==0 and i%2==0 else accent
		quad(details,shade+left,shade+right,lip+right,lip+left,fabric)
		panel(lip+left,lip+right,.19,fabric.darkened(.14))

func frontage(pos: Vector3) -> Vector3:
	var best := INF
	var destination := Vector3.ZERO
	var key := Vector2i(floori(pos.x/100),floori(pos.z/100))
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			for edge in road_edges.get(Vector2i(x,z),[]):
				var near := Geometry2D.get_closest_point_to_segment(Vector2(pos.x,pos.z),edge[0],edge[1])
				var dir := Vector3(near.x-pos.x,0,near.y-pos.z)
				if dir.length_squared()<best:
					best = dir.length_squared()
					destination = dir
	return destination.normalized()

func index_roads(ways: Array,id := "") -> void:
	edge_keys[id] = {}
	for road in ways:
		if road.tags.highway=="service": continue
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			var lo := (a.min(b)/100).floor()
			var hi := (a.max(b)/100).floor()
			for x in range(int(lo.x),int(hi.x)+1):
				for z in range(int(lo.y),int(hi.y)+1):
					var k := Vector2i(x,z)
					if not road_edges.has(k): road_edges[k]=[]
					road_edges[k].append([a,b,id])
					if id: edge_keys[id][k] = true

func parking_stripes(poly: PackedVector2Array) -> void:
	var longest := Vector2.ZERO
	var a := Vector2.ZERO
	for i in poly.size():
		var side := poly[i]-poly[i-1]
		if side.length_squared()>longest.length_squared():
			longest = side
			a = poly[i-1]
	var n := longest.normalized().orthogonal()
	if not Geometry2D.is_point_in_polygon(a+longest*.5+n,poly): n = -n
	var w := longest.normalized()*.055
	for j in range(1,int(longest.length()/2.9)):
		var p := a+longest.normalized()*2.9*j+n
		var q := p+n*5.2
		if not Geometry2D.is_point_in_polygon(p,poly) or not Geometry2D.is_point_in_polygon(q,poly): continue
		parking.park(p+n*2.6+longest.normalized()*1.45,n,poly)
		var mark := PackedVector3Array()
		for v in [p-w,p+w,q+w,q-w]:
			mark.append(Vector3(v.x,elevation(v.x,v.y)-.031,v.y))
		quad(details,mark[0],mark[1],mark[2],mark[3],Color("d7d8c8"))


# TIGER crossing just south of Miller Creek. The sign design is illustrative.
func city_sign():
	var sign := Node3D.new()
	tile_root.add_child(sign)
	sign.position = Vector3(-830.94,elevation(-830.94,435.03),435.03)
	sign.rotation.y = atan2(-.9069,.4213)
	for i in 4:
		var box := BoxMesh.new()
		var part := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("17503e") if i==3 else Color("e3e7da")
		box.size = [Vector3(.11,3.5,.11),Vector3(.11,3.5,.11),Vector3(4.8,1.85,.12),Vector3(4.68,1.73,.13)][i]
		part.position = [Vector3(-1.6,1.5,0),Vector3(1.6,1.5,0),Vector3(0,3,.16),Vector3(0,3,.17)][i]
		part.mesh = box
		part.material_override = mat
		sign.add_child(part)
	for i in 2:
		var title := Label3D.new()
		title.text = ["MISSOULA","CITY LIMIT"][i]
		title.font_size = 72
		title.pixel_size = [.011,.006][i]
		title.position = Vector3(0,3.27-i*.7,.25)
		title.outline_size = 0
		sign.add_child(title)
