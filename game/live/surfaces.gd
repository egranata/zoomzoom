extends RefCounted

# Surface records use normalized tile coordinates. Work in local metres
# throughout clipping, including at distant physics origins.
var mesh
var blocked := {}
const LAND := {"grass":"80985d","wood":"506f47","forest":"506f47","park":"80985d","farmland":"9c985d","sand":"c1aa83"}
const CELL := 16.
const LOT := Color("696c6e")
const LINE := Color("d9d7bd")

func populate(builder,scene:Dictionary):
	mesh = builder
	for row in scene.cover:
		if not LAND.has(row[0]) and row[0] not in ["water","parking"]: continue
		var water:bool = row[0]=="water"
		var rings := [mesh.polygon(row[1])]
		if row.size()>3:
			for hole in row[3]: rings.append(mesh.polygon(hole))
		if LAND.has(row[0]):
			fill(rings,"paint",.028,Color(LAND[row[0]]))
			continue
		fill(rings,"water" if water else "asphalt",.046 if water else .064,Color("37788c") if water else LOT)
		if not water and row.size()>2:
			for line in row[2]: stripe(mesh.point(line[0]),mesh.point(line[1]))
	for stream in scene.get("streams",[]):
		var a:Vector2 = mesh.point(stream[0])
		var b:Vector2 = mesh.point(stream[1])
		if a==b: continue
		var dir := a.direction_to(b)
		var radius := clampf(stream[2]*.5,.45,15.)
		var edge := dir.orthogonal()
		strip("paint",a,b,edge*(radius+.65),.035,Color("77795c"))
		strip("water",a-dir*.25,b+dir*.25,edge*radius,.044,Color("417e89"))
	if scene.get("aisles",[]): parking(scene)

func strip(layer:String,a:Vector2,b:Vector2,r:Vector2,h:float,color:Color):
	surface(layer,PackedVector2Array([a+r,b+r,b-r,a-r]),h,color)

func stripe(a:Vector2,b:Vector2):
	if a!=b: strip("paint",a,b,a.direction_to(b).orthogonal()*.062,.081,LINE)

# Preserve installed ownership even when a polygon starts inside a prepared
# cell and ends in a generated cell. Only split footprints near that boundary.
func surface(layer:String,poly:PackedVector2Array,h:float,color:Color):
	if not mesh.chart:
		mesh.drape_polygon(layer,poly,h,color)
		return
	var box := Rect2(poly[0],Vector2.ZERO)
	for p in poly: box = box.expand(p)
	box.position += mesh.tile_origin
	if not mesh.chart.bounds.intersects(box):
		mesh.drape_polygon(layer,poly,h,color)
		return
	for x in range(floori(box.position.x/250.),ceili(box.end.x/250.)):
		for y in range(floori(box.position.y/250.),ceili(box.end.y/250.)):
			var corner := Vector2(x,y)*250.
			if mesh.chart.installed(corner+Vector2.ONE*125.): continue
			corner -= mesh.tile_origin
			var piece:PackedVector2Array = mesh.cut(poly,Vector2.LEFT,-corner.x)
			piece = mesh.cut(piece,Vector2.RIGHT,corner.x+250.)
			piece = mesh.cut(piece,Vector2.UP,-corner.y)
			piece = mesh.cut(piece,Vector2.DOWN,corner.y+250.)
			if piece.size()>=3: mesh.drape_polygon(layer,piece,h,color)

# Between successive vertex heights the left and right banks are straight.
# Pair crossings by parity so islands and holes stay dry regardless of winding.
func fill(rings:Array,layer:String,h:float,color:Color):
	if rings[0].size()<3: return
	var edges := []
	var levels := {}
	for ring:PackedVector2Array in rings:
		if ring.size()<3: continue
		var a := ring[-1]
		for b in ring:
			if a.y!=b.y:
				levels[a.y] = true
				levels[b.y] = true
				edges.append([a,b] if a.y<b.y else [b,a])
			a = b
	edges.sort_custom(func(a,b):return a[0].y<b[0].y)
	var ys := levels.keys()
	ys.sort()
	var cursor := 0
	var active := []
	for i in range(1,ys.size()):
		var lo:float = ys[i-1]
		var hi:float = ys[i]
		if hi<=0. or lo>=mesh.extent.y: continue
		while cursor<edges.size() and edges[cursor][0].y<=lo:
			active.append(edges[cursor])
			cursor += 1
		var banks := []
		for j in range(active.size()-1,-1,-1):
			var a:Vector2 = active[j][0]
			var b:Vector2 = active[j][1]
			if b.y<=lo:
				active.remove_at(j)
				continue
			var x0 := lerpf(a.x,b.x,(lo-a.y)/(b.y-a.y))
			var x1 := lerpf(a.x,b.x,(hi-a.y)/(b.y-a.y))
			banks.append(Vector2(x0,x1))
		banks.sort_custom(func(a,b):return a.x+a.y<b.x+b.y)
		for j in range(1,banks.size(),2):
			var l:Vector2 = banks[j-1]
			var r:Vector2 = banks[j]
			surface(layer,PackedVector2Array([Vector2(l.x,lo),Vector2(r.x,lo),Vector2(r.y,hi),Vector2(l.y,hi)]),h,color)
			if mesh.triangles>=mesh.limit: return

func exclude(box:Rect2,shape:Variant=null):
	for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
		for y in range(floori(box.position.y/CELL),floori(box.end.y/CELL)+1):
			var key := Vector2i(x,y)
			if not blocked.has(key): blocked[key] = []
			blocked[key].append([box,shape])

func free_space(box:Rect2,a:Vector2,b:Vector2) -> bool:
	if not Rect2(Vector2.ZERO,mesh.extent).encloses(box): return false
	for x in range(floori(box.position.x/CELL),floori(box.end.x/CELL)+1):
		for y in range(floori(box.position.y/CELL),floori(box.end.y/CELL)+1):
			for occupied in blocked.get(Vector2i(x,y),[]):
				if not box.intersects(occupied[0]): continue
				var shape = occupied[1]
				if shape==null: return false
				if shape is PackedVector2Array:
					var corners := PackedVector2Array([box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)])
					if Geometry2D.intersect_polygons(shape,corners): return false
				else:
					if shape[0]==a and shape[1]==b: continue
					var center := box.get_center()
					if center.distance_to(Geometry2D.get_closest_point_to_segment(center,shape[0],shape[1]))<shape[2]: return false
	return true

func bounds(points:Array) -> Rect2:
	var box := Rect2(mesh.point(points[0]),Vector2.ZERO)
	for point in points: box = box.expand(mesh.point(point))
	return box

# Infer stall rows beside mapped parking aisles only. A parking POI alone
# conveys neither the angle of a driveway nor a safe place to add pavement.
func parking(scene:Dictionary):
	for building in scene.buildings:
		if building[0]: exclude(bounds(building[0]).grow(.25))
	for row in scene.cover:
		if row[0] in ["water","parking"] and row[1]: exclude(bounds(row[1]),mesh.polygon(row[1]))
	for stream in scene.get("streams",[]): exclude(bounds([stream[0],stream[1]]).grow(stream[2]*.5))
	for road in scene.roads:
		var radius:float = road[2]*.5
		if road[3]=="service":
			exclude(bounds([road[0],road[1]]).grow(radius),[mesh.point(road[0]),mesh.point(road[1]),radius+2.85])
		else: exclude(bounds([road[0],road[1]]).grow(radius))
	# Allocate a local budget so a single shopping centre cannot consume
	# the entire tile. Merge adjacent bays into one draped pavement strip.
	var districts := {}
	for aisle in scene.aisles:
		var a:Vector2 = mesh.point(aisle[0])
		var b:Vector2 = mesh.point(aisle[1])
		var count := floori((a.distance_to(b)-6.)/2.7)
		if count<2: continue
		var cell := Vector2i(((a+b)/500.).floor())
		if not districts.has(cell): districts[cell] = []
		districts[cell].append([a,b,count])
	for cell in districts:
		var budget := mini(160,ceili(1800./districts.size()))
		for row in districts[cell]:
			if budget<=0 or mesh.triangles>=mesh.limit: break
			var a:Vector2 = row[0]
			var dir := a.direction_to(row[1])
			var count := mini(row[2],ceili(budget*.5))
			for side in [-1.,1.]:
				var across:Vector2 = dir.orthogonal()*side
				var end := across*4.85
				var start := Vector2.ZERO
				var active := false
				for i in count+1:
					var p := a+dir*(3.+i*2.7)+across*2.45
					var q := p+dir*2.7
					var box := Rect2(p,Vector2.ZERO).expand(q).expand(p+end).expand(q+end)
					var valid := i<count and budget>0 and free_space(box.grow(.063),a,row[1])
					if active or valid: stripe(p+across*.22,p+end)
					if valid:
						if not active: start = p
						budget -= 1
					elif active:
						strip("asphalt",start+end*.5,p+end*.5,end*.5,.064,LOT)
					active = valid
