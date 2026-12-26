extends RefCounted

# Read-only bridge between an installed metre chart and Web Mercator tiles.
# Cached source geometry stays tile-local and can be reused by either renderer.
const N := 16384.
var origin:Dictionary
var owned:Dictionary
var terrain
var datum:float
var bounds:Rect2
var sizes := {}

func _init(id:int,grid):
	var region := preload("res://places/geo.gd").region(id)
	origin = region.origin
	owned = region.cells
	terrain = grid
	datum = {0:964.247395,100:1550.,200:0.}[id]
	bounds = Rect2(grid.bounds)

func base(key:Vector2i) -> Vector2:
	var lat := rad_to_deg(atan(sinh(PI*(1.-2.*key.y/N))))
	return Vector2((key.x*360./N-180.-origin.lon)*origin.east_per_degree,(origin.lat-lat)*origin.north_per_degree)

func cell(p:Vector2) -> Vector2i:
	var lat := deg_to_rad(origin.lat-p.y/origin.north_per_degree)
	var lon:float = origin.lon+p.x/origin.east_per_degree
	var rough := Vector2i(floori((lon+180.)*N/360.),floori((1.-asinh(tan(lat))/PI)*N*.5))
	# Use the same rounded boundaries that are sent to the mesh worker.
	var low := base(rough)
	var high := base(rough+Vector2i.ONE)
	if p.x<low.x: rough.x -= 1
	elif p.x>=high.x: rough.x += 1
	if p.y<low.y: rough.y -= 1
	elif p.y>=high.y: rough.y += 1
	return rough

func installed(p:Vector2) -> bool:
	return owned.has(Vector2i((p/250.).floor()))

func needed(key:Vector2i,point:Vector2,radius:float) -> bool:
	var box := Rect2(base(key),base(key+Vector2i.ONE)-base(key))
	var near := box.intersection(Rect2(point-Vector2.ONE*radius,Vector2.ONE*radius*2))
	if not near.has_area(): return false
	for x in range(floori(near.position.x/250.),ceili(near.end.x/250.)):
		for y in range(floori(near.position.y/250.),ceili(near.end.y/250.)):
			if not owned.has(Vector2i(x,y)): return true
	return false

func height(p:Vector2,raw:float) -> float:
	var edge := p.clamp(bounds.position,bounds.end)
	var dist := p.distance_to(edge)
	if dist>=480.: return raw-datum
	return lerpf(terrain.at(edge.x,edge.y),raw-datum,smoothstep(0.,480.,dist))

# Split at every ownership edge, even for long sparse highway segments.
func outside(row:Array,a:Vector2,b:Vector2) -> Array:
	var marks := [0.,1.]
	for axis in 2:
		if a[axis]==b[axis]: continue
		for n in range(floori(minf(a[axis],b[axis])/250.)+1,ceili(maxf(a[axis],b[axis])/250.)):
			marks.append(inverse_lerp(a[axis],b[axis],250.*n))
	marks.sort()
	var parts := []
	for i in range(1,marks.size()):
		var lo:float = marks[i-1]
		var hi:float = marks[i]
		if hi-lo<.000001 or installed(a.lerp(b,(lo+hi)*.5)): continue
		if marks.size()==2: return [row]
		var piece := row.duplicate()
		for k in 2:
			var t := lo if k==0 else hi
			piece[k] = [lerpf(row[0][0],row[1][0],t),lerpf(row[0][1],row[1][1],t)]
		piece[5] = {}
		parts.append(piece)
	return parts
