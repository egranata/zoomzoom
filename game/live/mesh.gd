extends RefCounted

# Tile-local positions keep mesh precision independent of the chart origin.
# Decorative layers share the same terrain and never contribute to collision.
var chart
var tile_origin := Vector2.ZERO
var extent := Vector2.ONE
var span: float
var heights: Array
var layers := {}
var pumps := {}
var roads := []
var counts := {}
var triangles := 0
var limit := 0
var wall_top := 0.
var wall_origin := Vector3.ZERO
const GRID := 64

func height(p:Vector2) -> float:
	var value := sample(p)
	return chart.height(p+tile_origin,value) if chart else value

func sample(p: Vector2) -> float:
	var uv := (p*GRID/(extent if chart else Vector2.ONE*span)).clamp(Vector2.ZERO,Vector2.ONE*GRID)
	var i := mini(63,int(uv.x))
	var j := mini(63,int(uv.y))
	var k := i+j*65
	var a := float(heights[k])
	var b := float(heights[k+1])
	var c := float(heights[k+65])
	var d := float(heights[k+66])
	var x := uv.x-i
	var y := uv.y-j
	if x+y<=1: return a+(b-a)*x+(c-a)*y
	return d+(c-d)*(1-x)+(b-d)*(1-y)

func xyz(p: Vector2,h:=0.) -> Vector3:
	return Vector3(p.x,height(p)+h,p.y)

func vertex(s: SurfaceTool,p: Vector3,color: Color):
	s.set_uv(Vector2(Vector2(p.x-wall_origin.x,p.z-wall_origin.z).length(),wall_top-p.y))
	s.set_color(color)
	s.add_vertex(p)

# Godot uses the mesh centre for distance culling. Keep whole decorative
# objects together so a nearby tree cannot vanish at a tile edge.
var clustered := false
var batch := ""
func cluster(p:Vector2):
	if clustered: batch = "_%d_%d" % [floori(p.x/160.),floori(p.y/160.)]

func tri(layer:String,a:Vector3,b:Vector3,c:Vector3,color:Color):
	if triangles>=limit: return
	triangles += 1
	var key := layer+batch if layer in ["detail","furniture"] else layer
	if not layers.has(key):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)
		layers[key] = surface
	var s: SurfaceTool = layers[key]
	vertex(s,a,color)
	vertex(s,b,color)
	vertex(s,c,color)
	counts[layer] += 1

func quad(layer:String,a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color):
	tri(layer,a,b,c,color)
	tri(layer,c,d,a,color)

# A wide road quad can straddle a terrain ridge and pass under it. Split
# highway surfaces on the same grid lines and diagonals as the ground.
# Clip the overhang to this tile so an extrapolated lip cannot cover the
# adjoining road. Work in grid coordinates for exact edge comparisons.
var drape := false

func cut(poly:PackedVector2Array,axis:Vector2,level:float) -> PackedVector2Array:
	var result := PackedVector2Array()
	if poly.is_empty(): return result
	var prev := poly[-1]
	var d := prev.dot(axis)-level
	for p in poly:
		var next := p.dot(axis)-level
		if d*next<0.: result.append(prev.lerp(p,d/(d-next)))
		if next<=0.: result.append(p)
		prev = p
		d = next
	return result

func pavement(layer:String,a:Vector2,b:Vector2,r:Vector2,h:float,color:Color):
	drape_polygon(layer,PackedVector2Array([a+r,b+r,b-r,a-r]),h,color)

# Split a convex footprint along terrain triangle edges before lifting it.
func drape_polygon(layer:String,footprint:PackedVector2Array,h:float,color:Color):
	var scale := extent/GRID
	var pieces := [Transform2D(0.,Vector2.ONE/scale,0.,Vector2.ZERO)*footprint]
	for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
		var split := []
		for poly:PackedVector2Array in pieces:
			var lo := INF
			var hi := -INF
			for v in poly:
				var x := v.dot(axis)
				lo = minf(lo,x)
				hi = maxf(hi,x)
			if axis!=Vector2.ONE:
				if hi<=0. or lo>=GRID: continue
				if lo<0.: poly = cut(poly,-axis,0.)
				if hi>GRID: poly = cut(poly,axis,GRID)
			for n in range(floori(maxf(0.,lo))+1,ceili(minf(2.*GRID if axis==Vector2.ONE else GRID,hi))):
				var left := cut(poly,axis,n)
				if left.size()>=3: split.append(left)
				poly = cut(poly,-axis,-n)
				if poly.size()<3: break
			if poly.size()>=3: split.append(poly)
		pieces = split
	for poly:PackedVector2Array in pieces:
		var first := xyz(poly[0]*scale,h)
		var last := xyz(poly[1]*scale,h)
		for i in range(2,poly.size()):
			var next := xyz(poly[i]*scale,h)
			if (last-first).cross(next-first).length_squared()>1e-10:
				tri(layer,first,last,next,color)
			last = next

func strip(layer:String,a:Vector2,b:Vector2,r:Vector2,h:float,color:Color):
	if drape:
		pavement(layer,a,b,r,h,color)
		return
	quad(layer,xyz(a+r,h),xyz(b+r,h),xyz(b-r,h),xyz(a-r,h),color)

func point(p:Array) -> Vector2:
	return Vector2(p[0],p[1])*extent

func road(seg:Array,base:Vector2):
	var a := point(seg[0])
	var b := point(seg[1])
	var dir := a.direction_to(b)
	if dir==Vector2.ZERO: return
	cluster((a+b)*.5)
	var half := float(seg[2])*.5
	var across := dir.orthogonal()
	var obs: Dictionary = seg[5]
	var kind: String = seg[3]
	var covered := bool(obs.get("underpass",false))
	drape = covered or kind in ["motorway","trunk","primary"]
	var origin := a+base
	var end := b+base
	var street := {"name":seg[4],"points":[[origin.x,origin.y],[end.x,end.y]],"tags":{"highway":kind},"width":seg[2],"oneway":seg[6]}
	if covered:
		street.tags.tunnel = "yes"
		street.covered = true
	elif obs.has("crossing"):
		street.crossing = obs.crossing
	roads.append(street)
	var steps := maxi(1,ceili(a.distance_to(b)/5.))
	if not covered and half>3 and kind not in ["motorway","trunk"]:
		for side in [-1,1]:
			var edge:Vector2 = across*side*(half+1.1)
			if a.distance_to(b)>14:
				strip("paint",a+edge+dir*6,b+edge-dir*6,across*.95,.085,Color("b6b2a6"))
			if a.distance_to(b)>30:
				var origin3 := xyz(a.lerp(b,.5)+edge)
				var top := origin3+Vector3.UP*7.5
				var pole := Vector3(.067,0,.067)
				var side3 := Vector3(.067,0,-.067)
				quad("furniture",origin3-pole,origin3+pole,top+pole,top-pole,Color("535456"))
				quad("furniture",origin3-side3,origin3+side3,top+side3,top-side3,Color("535456"))
				var arm := top-Vector3(edge.x,0,edge.y).normalized()*1.6
				quad("furniture",top,arm,arm+Vector3.UP*.16,top+Vector3.UP*.1,Color("33383a"))
	for station in obs.get("crossing",[]):
		var middle:Vector2 = a+dir*station
		strip("paint",middle-dir*.21,middle+dir*.21,across*(half-.55),.142,Color("e3e1d5"))
	var asphalt := Color("505357") if kind!="track" else Color("87735c")
	for i in steps:
		var p := a.lerp(b,float(i)/steps)
		var q := a.lerp(b,float(i+1)/steps)
		strip("asphalt",p-dir*.38,q+dir*.38,across*half,.105,asphalt)
		if covered:
			var edge := across*(half+.5)
			for side in [edge,-edge]:
				quad("walls",xyz(p+side,-.3),xyz(q+side,-.3),xyz(q+side,5.2),xyz(p+side,5.2),Color("85827e"))
			quad("walls",xyz(p+edge,5.2),xyz(q+edge,5.2),xyz(q-edge,5.2),xyz(p-edge,5.2),Color("565455"))
		if half<4: continue
		var lines: Array = obs.get("lines",[])
		if obs.get("median",false):
			strip("paint",p,q,across*.65,.135,Color("b0ab98"))
		elif lines.is_empty() and not seg[6]:
			strip("paint",p,q,across*.075,.136,Color("ecbd55"))
		for line in lines:
			var offset := -across*float(line)*.5
			strip("paint",p+offset,q+offset,across*.09,.137,Color("eeeade"))
		if seg[6] and i%2==1:
			strip("paint",p,p.lerp(q,.63),across*.075,.134,Color("eeeade"))
		for side in [-1,1]:
			var margin: float = half-.27
			if obs.has("edges"): margin = clampf(obs.edges[int(side<0)]*.5-.2,half-1.,half-.1)
			var curb:Vector2 = across*side*margin
			strip("paint",p+curb,q+curb,across*.07,.131,Color("dddacb"))
			if kind in ["motorway","trunk"]:
				var shoulder:Vector2 = across*side*(half+.65)
				strip("ground",p+shoulder,q+shoulder,across*.65,.064,Color("777775"))
	drape = false

func polygon(points:Array) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for p in points:
		poly.append(point(p))
	if poly.size()>1 and poly[0]==poly[-1]: poly.resize(poly.size()-1)
	return poly

func building(record:Array):
	var poly := polygon(record[0])
	if poly.size()<3: return
	cluster(poly[0])
	var h := float(record[1])
	var seed_id := int(record[2])
	var wall:Color = [Color("b29e88"),Color("9d7666"),Color("cdbeaa"),Color("a69990"),Color("c3b9a2")][seed_id%5]
	if record.size()>5:
		match int(record[5]):
			1: wall = wall.lightened(.17)
			2,4: wall = Color("978d80")
			3: wall = Color("a9aaad")
			5: wall = Color("995f48")
	if h>19: wall = Color("84959e")
	var roof := Color(record[3]) if record[3] else wall.darkened(.37)
	var top := height(poly[0])+h
	var up := Vector3.UP
	var glass := Color("354d5a")
	for i in poly.size():
		var a := poly[i-1]
		var b := poly[i]
		var u := Vector3(a.x,top,a.y)
		var v := Vector3(b.x,top,b.y)
		wall_top = top
		wall_origin = u
		quad("walls",xyz(a,-1),xyz(b,-1),v,u,wall)
		if counts.detail>44000 or u.distance_to(v)<3: continue
		var panels := mini(20,int(u.distance_to(v)/3))
		var step := (v-u)/panels
		var n := up.cross(step).normalized()*.09
		for j in mini(12,maxi(1,int(h/3.3))):
			var edge := u-up*(1+j*3.25)+n
			for k in panels:
				var window := edge+step*(k+.18)
				quad("detail",window,window-up*1.55,window+step*.65-up*1.55,window+step*.65,glass)
	if record.size()>4 and record[4]>=0 and poly.size()==4:
		var k := int(record[4])
		var a := Vector3(poly[k].x,top,poly[k].y)
		var b := Vector3(poly[k+1].x,top,poly[k+1].y)
		var c := Vector3(poly[k+2].x,top,poly[k+2].y)
		var d := Vector3(poly[(k+3)%4].x,top,poly[(k+3)%4].y)
		var rise := Vector3.UP*minf(2.5,a.distance_to(b)*.22)
		var m := (a+b)*.5+rise
		var n := (c+d)*.5+rise
		quad("walls",a,m,n,d,roof)
		quad("walls",m,b,c,n,roof)
		tri("walls",a,b,m,wall)
		tri("walls",c,d,n,wall)
		return
	var indices := Geometry2D.triangulate_polygon(poly)
	for i in range(0,indices.size(),3):
		var a := poly[indices[i]]
		var b := poly[indices[i+1]]
		var c := poly[indices[i+2]]
		tri("walls",Vector3(a.x,top,a.y),Vector3(b.x,top,b.y),Vector3(c.x,top,c.y),roof)

# Suppress isolated DEM spikes without depending on which neighbours are
# resident. Each edge is filtered along its own axis only, and corner
# samples stay fixed, so both tiles compute identical shared elevations.
func smooth_grid(raw:Array) -> Array:
	var values := raw.duplicate()
	for _pass in 4:
		for stride in [1,GRID+1]:
			var next := values.duplicate()
			for line in range(GRID+1):
				var start: int = line*(GRID+1 if stride==1 else 1)
				for i in range(1,GRID):
					var k: int = start+i*stride
					next[k] = (values[k-stride]+2.*values[k]+values[k+stride])*.25
			values = next
	return values

func build(scene:Dictionary,width:float,base:Vector2,memory:int) -> Dictionary:
	limit = floori(memory/450.)
	span = width
	tile_origin = base
	extent = chart.base(Vector2i(scene.x+1,scene.y+1))-base if chart else Vector2.ONE*span
	heights = smooth_grid(scene.heights)
	for key in ["ground","asphalt","walls","detail","paint","furniture","water"]:
		counts[key] = 0
	for y in GRID:
		for x in GRID:
			var p := Vector2(x,y)*extent/GRID
			var d := Vector2.RIGHT*extent/GRID
			var e := Vector2.DOWN*extent/GRID
			if chart and chart.bounds.encloses(Rect2(p+base,d+e)): continue
			quad("ground",xyz(p+d),xyz(p+d+e),xyz(p+e),xyz(p),Color("a19e82"))
	for row in scene.roads:
		if chart:
			for piece in chart.outside(row,base+point(row[0]),base+point(row[1])): road(piece,base)
		else: road(row,base)
	preload("res://live/surfaces.gd").new().populate(self,scene)
	for row in scene.buildings:
		if row.size()>6 and row[6]=="canopy": continue
		if (counts.walls+counts.detail+counts.paint+counts.asphalt)*450>memory: return {"error":"Increase scenery memory"}
		if not chart or not chart.installed(base+point(row[0][0])): building(row)
	preload("res://live/fuel.gd").new().populate(self,scene)
	preload("res://live/vegetation.gd").new().populate(self,scene)
	if triangles>=limit: return {"error":"Increase scenery memory"}
	var tile := {"pumps":pumps,"arrays":{},"shapes":{},"meshes":{},"roads":roads,"cost":triangles*300,"counts":counts}
	for key in layers:
		var s:SurfaceTool = layers[key]
		s.generate_normals()
		tile.arrays[key] = s.commit_to_arrays()
	if OS.get_thread_caller_id()==OS.get_main_thread_id(): publish(tile)
	return tile

# Never wait for a rendering-server readback on the worker. The scene
# may be joining that worker while quitting or returning to the menu.
static func publish(tile:Dictionary):
	for key in tile.arrays:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,tile.arrays[key])
		tile.meshes[key] = mesh
		if key in ["ground","asphalt","walls"]:
			var shape := mesh.create_trimesh_shape()
			shape.backface_collision = true
			tile.shapes[key] = shape
	tile.erase("arrays")
