extends RefCounted

# Decorative only. Keep foliage below 2 MiB of the tile's mesh estimate
# (300 bytes/triangle), leaving collision and the route graph untouched.
const BUDGET := 6600
const CELL := 48.
const RADIUS := 3.5
var rng := RandomNumberGenerator.new()
var blocks := {}
var source
var bounds:Rect2

func block(box:Rect2,shape:Variant=null):
	var area := box.intersection(bounds)
	if not area.has_area(): return
	var low := Vector2i((area.position/CELL).floor())
	var high := Vector2i((area.end/CELL).floor())
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var key := Vector2i(x,y)
			if not blocks.has(key): blocks[key] = []
			blocks[key].append([area,shape])

func box_of(poly:PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0],Vector2.ZERO)
	for p in poly: box = box.expand(p)
	return box

func excludes(scene:Dictionary):
	for row in scene.roads+scene.get("streams",[]):
		var a:Vector2 = source.point(row[0])
		var b:Vector2 = source.point(row[1])
		var margin := .5*float(row[2])+RADIUS+2.
		block(Rect2(a,b-a).abs().grow(margin),[a,b,margin])
	# Inferred parking bays extend 7.3 m from their service aisle.
	for row in scene.get("aisles",[]):
		var a:Vector2 = source.point(row[0])
		var b:Vector2 = source.point(row[1])
		block(Rect2(a,b-a).abs().grow(11.),[a,b,11.])
	for building in scene.buildings:
		if building[0]: block(box_of(source.polygon(building[0])).grow(RADIUS))
	for p in scene.get("parking_points",[]):
		block(Rect2(source.point(p),Vector2.ZERO).grow(18.))
	for station in scene.get("fuel",[]):
		block(Rect2(source.point(station.point),Vector2.ZERO).grow(22.))
		if station.get("roof"): block(box_of(source.polygon(station.roof)).grow(RADIUS))
	for row in scene.cover:
		if row.size()>3:
			for hole in row[3]:
				if hole:
					var cutout:PackedVector2Array = source.polygon(hole)
					block(box_of(cutout),cutout)
		if row[0] in ["water","wetland","parking","playground","pitch","track","sand","rock","industrial","commercial","retail","farmland"] and row[1]:
			var poly:PackedVector2Array = source.polygon(row[1])
			block(box_of(poly),poly)

func clear_at(p:Vector2) -> bool:
	if source.chart:
		for corner in [Vector2.ONE,Vector2(-1,1),Vector2(1,-1),-Vector2.ONE]:
			if source.chart.installed(source.tile_origin+p+corner*RADIUS): return false
	for obstacle in blocks.get(Vector2i((p/CELL).floor()),[]):
		if not obstacle[0].has_point(p): continue
		var shape = obstacle[1]
		if shape==null: return false
		if shape is PackedVector2Array:
			if Geometry2D.is_point_in_polygon(p,shape): return false
		elif p.distance_to(Geometry2D.get_closest_point_to_segment(p,shape[0],shape[1]))<shape[2]:
			return false
	return true

func populate(builder,scene:Dictionary):
	source = builder
	var ceiling := mini(BUDGET+int(builder.triangles),int(builder.limit)-1)
	if ceiling-builder.triangles<26: return
	bounds = Rect2(Vector2.ZERO,builder.extent).grow(-RADIUS)
	if not bounds.has_area(): return
	blocks.clear()
	var key := Vector2i(scene.get("x",0),scene.get("y",0))
	rng.seed = hash(key)
	# Regional approximations from the z14 Web Mercator tile center. Prefer
	# mapped wood and parks everywhere, including in the dry Great Basin.
	var lat := rad_to_deg(atan(sinh(PI*(1.-2.*(key.y+.5)/16384.))))
	var lon := (key.x+.5)*360./16384.-180.
	var basin := lat>=37 and lat<42.5 and lon>=-120 and lon < -112.
	var pine := .68 if lat>=45. and lat<55. else .18
	var canopy := []
	var scattered := []
	for row in scene.cover:
		var wood:bool = row[0] in ["wood","forest","park"]
		if not wood and row[0] not in ["grass","residential","scrub"]: continue
		if row[1].size()<3: continue
		var poly:PackedVector2Array = source.polygon(row[1])
		var area := bounds.intersection(box_of(poly))
		if not area.has_area(): continue
		var spacing := 25. if wood else 56.
		var count := mini(1200,ceili(area.get_area()/(spacing*spacing)))
		count = mini(count,2400-(canopy.size() if wood else scattered.size()))
		for i in count:
			var p := area.position+Vector2(rng.randf(),rng.randf())*area.size
			if not Geometry2D.is_point_in_polygon(p,poly): continue
			if wood: canopy.append([p,false])
			else: scattered.append([p,row[0]=="scrub" or (basin and row[0]=="grass")])
	if basin:
		for i in mini(700,int(bounds.get_area()/4500.)):
			scattered.append([bounds.position+Vector2(rng.randf(),rng.randf())*bounds.size,true])
	if not canopy and not scattered: return
	excludes(scene)
	for pool in [canopy,scattered]:
		# Random order avoids concentrating a limited budget at one end of a tile.
		while pool and builder.triangles+26<=ceiling:
			var slot := rng.randi_range(0,pool.size()-1)
			var plant:Array = pool[slot]
			pool[slot] = pool[-1]
			pool.pop_back()
			var p:Vector2 = plant[0]
			if not clear_at(p): continue
			source.cluster(p)
			block(Rect2(p,Vector2.ZERO).grow(6.))
			var root:Vector3 = source.xyz(p)
			if plant[1]:
				crown(root-Vector3.UP*.12,rng.randf_range(.5,1.1),rng.randf_range(.45,1.2),Color("8e9367").lerp(Color("b6ac7b"),rng.randf()),3)
			else: tree(root,rng.randf()<pine)

func ring(base:Vector3,radius:float,n:int,phase:float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in n:
		var angle := phase+TAU*i/n
		points.append(base+Vector3(cos(angle),0.,sin(angle))*radius*rng.randf_range(.8,1.1))
	return points

# A dark skirt, sloping sides and lighter top make the silhouette legible
# from the road as well as from above.
func crown(base:Vector3,h:float,r:float,tint:Color,n:int):
	var angle := rng.randf()*TAU
	var lower := ring(base+Vector3.UP*h*.24,r,n,angle)
	var upper := ring(base+Vector3.UP*h*.69,r*.8,n,angle+.29)
	for i in n:
		source.tri("detail",base,lower[i],lower[i-1],tint.darkened(.35))
		source.quad("detail",lower[i-1],lower[i],upper[i],upper[i-1],tint.darkened(rng.randf()*.17))
		source.tri("detail",upper[i-1],upper[i],base+Vector3.UP*h,tint)

func tree(root:Vector3,conifer:bool):
	var h := rng.randf_range(8.,15.) if conifer else rng.randf_range(6.,11.)
	var foot := ring(root-Vector3.UP*.25,.22,3,0.)
	var top := ring(root+Vector3.UP*h*.5,.14,3,0.)
	for i in 3: source.quad("detail",foot[i-1],foot[i],top[i],top[i-1],Color("745c45"))
	if conifer:
		var green := Color("35543e").lerp(Color("517256"),rng.randf())
		for tier in 2:
			var low := root+Vector3.UP*h*(.18+tier*.29)
			var tips := ring(low,h*(.18-tier*.053),5,rng.randf()*TAU)
			for i in 5:
				source.tri("detail",tips[i-1],tips[i],low+Vector3.UP*h*.53,green.darkened(.16 if tier==0 else 0.))
				source.tri("detail",low,tips[i],tips[i-1],green.darkened(.34))
	else:
		crown(root+Vector3.UP*h*.25,h*.75,h*.28,Color("547541").lerp(Color("91a54d"),rng.randf()),5)
