extends SceneTree
# Isolated road graph test. Requires no launcher, city data, or driving route UI.
var roads
var data: Dictionary
var options := OS.get_cmdline_user_args()
var last := Vector2.INF
var failures := {}
var wheels := 0
var boxes := 0
var box := BoxShape3D.new()
var query := PhysicsShapeQueryParameters3D.new()
var terrain
var inspected := {}

func _initialize():
	run.call_deferred()

func issue(kind: String, detail):
	failures[kind] = failures.get(kind,0)+1
	if failures[kind]<=5: print("FAIL ",kind," ",detail)

func height(x: float,z: float) -> float:
	return terrain.at(x,z) if terrain else 0.0

func v(pair: Array) -> Vector2:
	return Vector2(pair[0],pair[1])

func move(p: Vector2):
	if p.distance_to(last)<210: return
	roads.update_focus(p)
	last = p
	await physics_frame
	await physics_frame
	if roads.find_child("BitterrootTrailBridge",true,false):
		issue("Montana landmark",p)

func surface(p: Vector2,id: String,expected := "asphalt"):
	var h: float = roads.deck_height(p,id)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,h+0.8,p.y),Vector3(p.x,h-0.8,p.y))
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	wheels += 1
	if hit.is_empty() or hit.collider.get_meta("surface","")!=expected or absf(hit.position.y-h)>0.14:
		issue("wheel",[id,p,h,hit.get("position")])

func segment(a: Vector2,b: Vector2,id: String):
	var road: Dictionary = roads.by_id[id]
	var lanes := int(road.lanes)
	var dir := a.direction_to(b)
	var n := maxi(1,ceili(a.distance_to(b)/3.0))
	var w := float(road.width)/lanes
	var space := root.world_3d.direct_space_state
	var rot := Basis(Vector3.UP,atan2(dir.x,dir.y))
	box.size = Vector3(1.85,1.22,a.distance_to(b)/n+0.06)
	for j in n:
		var p := a.lerp(b,(j+0.5)/n)
		await move(p)
		if not roads.loaded.has(id): issue("not loaded",[id,p])
		for lane in lanes:
			var center := p+dir.orthogonal()*w*(lane+0.5-lanes*0.5)
			for delta in [-0.77,0.77]:
				surface(center+dir.orthogonal()*float(delta),id)
			var y: float = roads.deck_height(center,id)
			query.transform = Transform3D(rot,Vector3(center.x,y+.86,center.y))
			boxes += 1
			for hit in space.intersect_shape(query):
				if hit.collider.get_meta("surface","") not in ["asphalt","dirt"]:
					issue("obstruction",[id,center,hit.collider.name])
	inspected[id] = true

func route(points: Array,ids: Array):
	if ids.size()+1!=points.size() or ids.is_empty():
		issue("route mismatch",ids.size())
		return
	for i in ids.size():
		var a := v(points[i])
		var b := v(points[i+1])
		if not roads.by_id.has(ids[i]):
			issue("missing id",ids[i])
			continue
		if i>0 and roads.by_id.has(ids[i-1]):
			var gap: float = roads.deck_height(a,ids[i-1])-roads.deck_height(a,ids[i])
			if absf(gap)>0.08: issue("step",[ids[i-1],ids[i],a,gap])
		await segment(a,b,ids[i])

func seams():
	for id in roads.approaches_90:
		var road: Dictionary = roads.by_id[id]
		for side in [0,-1]:
			var p := v(road.points[side])
			for link in roads.ends[road.nodes[side]]:
				var gap: float = roads.deck_height(p,id)-roads.deck_height(p,link.id)
				if absf(gap)>.08: issue("elevated seam",[id,link.id,gap,p])

func crossings():
	var count := 0
	for r in data.roads:
		if not r.tags.has("bridge") or r.tags.bridge=="no": continue
		var accepted := {}
		for i in range(1,r.points.size()):
			var a := v(r.points[i-1])
			var b := v(r.points[i])
			var lo: Vector2i = roads._cell(a.min(b))
			var hi: Vector2i = roads._cell(a.max(b))
			for x in range(lo.x,hi.x+1):
				for z in range(lo.y,hi.y+1):
					for edge in roads.grid.get(Vector2i(x,z),[]):
						if accepted.has(edge[3]) or edge[3]==r.id: continue
						var lower: Dictionary = roads.by_id[edge[3]]
						if int(lower.tags.get("layer",0)) >= int(r.tags.get("layer",0)): continue
						var p = Geometry2D.segment_intersects_segment(a,b,edge[0],edge[1])
						if p==null or p.distance_to(v(r.points[0]))<1 or p.distance_to(v(r.points[-1]))<1: continue
						accepted[edge[3]] = true
						count += 1
						var clearance: float = roads.deck_height(p,r.id)-roads.deck_height(p,lower.id)
						if clearance<4.5: issue("clearance",[r.id,lower.id,p,clearance])
	print("Grade separated crossings ",count)

func run():
	if options.is_empty():
		printerr("Pass the Elko JSON path as the first game argument")
		quit(2)
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(options[0]))
	if "--dem" in options:
		var path := "res://m3/elko/terrain.bin"
		terrain = load("res://terrain_grid.gd").new()
		terrain.configure({},path,FileAccess.get_sha256(path))
	query.shape = box
	roads = load("res://roads.gd").new()
	root.add_child(roads)
	roads.set_process(false)
	if "--streamed" in options:
		roads.build({"region":"elko","roads":[],"origin":data.origin,"junctions":[],"connectors":[]},height)
		if not roads.inject_chunk("elko",data): issue("mount","elko")
	else: roads.build(data,height)
	crossings()
	seams()
	var exits := {}
	var speeds := 0
	for block in roads.sign_blocks.values():
		for item in block:
			if item.size()==3:
				speeds += 1
			else:
				var number: String = item[3][2]
				exits[number] = exits.get(number,0)+1
	for number in ["292","298","301","303","310","314","317"]:
		if exits.get(number)!=2: issue("exit signs",number)
	if speeds==0: issue("missing limits","I-80")
	print("Exits ",exits," speed signs ",speeds)
	await move(Vector2.ZERO)
	# Fixture on an explicitly tagged dirt track northeast of central Elko.
	var trail := Vector2(806.1265,-735.4)
	await move(trail)
	surface(trail,"242667468","dirt")
	for spawn in data.spawns:
		var p := v(spawn.point)
		await move(p)
		for side in [-.77,.77]:
			surface(p+v(spawn.direction).orthogonal()*float(side),spawn.road)
	if not "--spawns-only" in options:
		if not "--ramps-only" in options:
			await route(data.route,data.route_edges)
			await route(data.west,data.west_edges)
		if "--ramps" in options or "--ramps-only" in options:
			for r in data.roads:
				if r.tags.highway!="motorway_link": continue
				for i in range(1,r.points.size()):
					await segment(v(r.points[i-1]),v(r.points[i]),r.id)
				for end in [0,-1]:
					var p := v(r.points[end])
					for link in roads.ends[r.nodes[end]]:
						var gap: float = roads.deck_height(p,r.id)-roads.deck_height(p,link.id)
						if absf(gap)>.08: issue("ramp seam",[r.id,link.id,gap,p])
	print("ways ",inspected.size()," wheels ",wheels," boxes ",boxes," signs ",roads.sign_sites.size()," failures ",failures)
	if "--streamed" in options:
		roads.retire_chunk("elko")
		roads.update_focus(Vector2.ZERO)
		if roads.active_cells or roads.sign_sites or roads.by_id: issue("stale region",roads.active_cells.size())
	quit(int(not failures.is_empty()))
