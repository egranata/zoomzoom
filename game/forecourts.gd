extends RefCounted

# Aerial estimates in metres east/south of each roof's mean vertex.
# Keep the grass between US 93 and the Ronan forecourts. Connect only
# at observed entrances. These paved surfaces add no GPS edges.
const APRONS := {
	"707080606": [[-46,15],[-16,15],[-16,-18],[15,-18],[15,28],[-46,28]],
	"707080612": [[-20,-13],[23,-13],[23,20],[-20,20]],
	"881765685": [[-39,-46],[-18,-46],[15,-30],[15,48],[5,56],[-8,53],[-14,44],[-14,-34],[-39,-34]],
	"698413644": [[-13,-8],[10,-8],[10,13],[-13,15]],
	"698413645": [[-10,-11],[3.5,-11],[4.25,-2.9],[9,-2.2],[9,6.47],[-10,6.47]],
	"1290671211": [[-18,-19],[27,-19],[27,15],[-4,15],[-18,6]],
	"1087634409": [[-28,15],[-10,-7],[-4,-15],[16,2],[-7,34]]
}
const ISLANDS := {
	"231753780": [[-2,0],[2,0]],
	"707080606": [[-8,-3],[8,3]],
	"707080612": [[-10,3],[14,3]],
	"881765685": [[-8,0],[8,0]],
	"698413644": [[-3,0],[3,0]],
	"698413645": [[0,-3],[0,3]],
	"1290671211": [[-9,-1],[9,-1]],
	"1087634409": [[-5,-5],[5,5]]
}

# Clip each triangle at the same NW-SE diagonals as the installed terrain.
# This avoids both buried pavement and a step at the road edge on a grade.
static func pave(district,poly:PackedVector2Array):
	var ids := Geometry2D.triangulate_polygon(poly)
	var parts := []
	for i in range(0,ids.size(),3):
		parts.append(PackedVector2Array([poly[ids[i]],poly[ids[i+1]],poly[ids[i+2]]]))
	var cutter = preload("res://live/mesh.gd").new()
	const STEP = preload("res://terrain_grid.gd").STEP
	for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2(1,-1)]:
		var next := []
		for piece:PackedVector2Array in parts:
			var lo := INF
			var hi := -INF
			for p in piece:
				lo = minf(lo,p.dot(axis))
				hi = maxf(hi,p.dot(axis))
			for n in range(floori(lo/STEP)+1,ceili(hi/STEP)):
				var cut:PackedVector2Array = cutter.cut(piece,axis,n*STEP)
				if cut.size()>=3: next.append(cut)
				piece = cutter.cut(piece,-axis,-n*STEP)
			if piece.size()>=3: next.append(piece)
		parts = next
	for piece:PackedVector2Array in parts:
		var top := PackedVector3Array()
		for p in piece: top.append(Vector3(p.x,district.elevation(p.x,p.y)-.017,p.y))
		for i in range(2,top.size()):
			district.tri(district.structures,top[0],top[i-1],top[i],Color("858683"))

static func island(district,p:Vector2,roof:float):
	var base:float = district.elevation(p.x,p.y)
	district.pumps[p] = base
	for spec in [[.18,roof,roof-base,"dadbda"],[.55,base+1.7,1.7,"187573"],[.58,base+1.5,.38,"283547"]]:
		var h:float = spec[0]
		var corners := [Vector3(-h,0,-h),Vector3(h,0,-h),Vector3(h,0,h),Vector3(-h,0,h)]
		var origin := Vector3(p.x,spec[1],p.y)
		for i in 4:
			district.panel(origin+corners[i-1],origin+corners[i],spec[2],Color(spec[3]))

static func build(district,item:Dictionary,top:PackedVector3Array,center:Vector3) -> bool:
	# The prepared Seattle pack retains the Shell roof name but no amenity.
	if item.tags.get("building")!="roof": return false
	if item.tags.get("amenity")!="fuel" and item.id!="231753780": return false
	var origin := Vector2(center.x,center.z)
	var poly := PackedVector2Array()
	if APRONS.has(item.id):
		for offset in APRONS[item.id]: poly.append(origin+Vector2(offset[0],offset[1]))
	else:
		for v in top: poly.append(Vector2(v.x,v.z))
	pave(district,poly)
	if not district.enhanced:
		district.pumps[origin] = district.elevation(origin.x,origin.y)
		return true
	for i in top.size():
		district.panel(top[i-1]-Vector3.UP*.17,top[i]-Vector3.UP*.17,.55,Color("e4e1d4"))
		district.panel(top[i-1],top[i],.17,Color("187573"))
	if ISLANDS.has(item.id):
		for offset in ISLANDS[item.id]:
			island(district,origin+Vector2(offset[0],offset[1]),center.y)
	else:
		# A service lane may cross the roof. Never place pumps in its path.
		for v in top:
			var p := Vector2(v.x,v.z).move_toward(origin,1.2)
			if Geometry2D.is_point_in_polygon(p,poly) and not district.roads._occupied(p,"",1.):
				island(district,p,center.y)
	return true
