extends SceneTree

const Builder = preload("res://live/mesh.gd")
const Plants = preload("res://live/vegetation.gd")
const LOT = [[.2,.2],[.4,.2],[.4,.4],[.2,.4]]
const TILE = [[0.,0.],[1.,0.],[1.,1.],[0.,1.]]
var failures := 0

class Chart:
	func installed(p:Vector2) -> bool:
		return p.x<620.
	func height(_p:Vector2,h:float) -> float:
		return h

func check(ok:bool,message:String):
	if not ok:
		printerr("FAIL ",message)
		failures += 1

func build(scene:Dictionary,limit:=100000,chart=null) -> PackedVector3Array:
	var b := Builder.new()
	b.span = 400.
	b.extent = Vector2.ONE*400.
	b.tile_origin = Vector2(420,250)
	b.chart = chart
	b.heights.resize(4225)
	b.heights.fill(0.)
	b.layers.detail = SurfaceTool.new()
	b.layers.detail.begin(Mesh.PRIMITIVE_TRIANGLES)
	b.limit = limit
	b.counts.detail = 0
	Plants.new().populate(b,scene)
	check(b.triangles<limit and b.triangles<=Plants.BUDGET,"triangle budget")
	if not b.triangles: return PackedVector3Array()
	return b.layers.detail.commit_to_arrays()[Mesh.ARRAY_VERTEX]

func _initialize():
	var scene := {"x":2611,"y":5716,"roads":[],"cover":[["forest",TILE,[],[LOT]]],"buildings":[]}
	var trees := build(scene)
	check(trees.size()>300 and trees==build(scene),"repeatable trees")
	check(build(scene,26).is_empty() and build(scene,27).size()==78,"only whole trees")
	for p in trees:
		check(p.x>=0 and p.z>=0 and p.x<=400 and p.z<=400,"overhang")
		check(not Rect2(84,84,72,72).has_point(Vector2(p.x,p.z)),"hole")
	var half := build(scene,100000,Chart.new())
	check(half.size()>0 and half.size()<trees.size(),"ownership")
	for p in half: check(p.x>=200,"inside authored chart")
	for kind in ["water","parking","pitch"]:
		scene.cover.append([kind,TILE,[]])
		check(build(scene).is_empty(),"trees in "+kind)
		scene.cover.pop_back()
	scene.buildings = [[TILE]]
	check(build(scene).is_empty(),"trees in building")
	scene.buildings = []
	scene.roads = [[[0.,.5],[1.,.5],14]]
	scene.streams = [[[.5,0.],[.5,1.],10]]
	scene.aisles = [[[.15,.65],[.85,.65]]]
	scene.parking_points = [[.25,.8]]
	scene.fuel = [{"point":[.85,.75],"roof":[]}]
	var masked := build(scene)
	check(masked.size()>0 and masked.size()<trees.size(),"all or no trees filtered")
	for v in masked:
		var p := Vector2(v.x,v.z)
		check(absf(p.y-200.)>7. and absf(p.x-200.)>5.,"road or waterway")
		check(p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(60,260),Vector2(340,260)))>7.3,"aisle bays")
		check(p.distance_to(Vector2(100,320))>14. and p.distance_to(Vector2(340,300))>18.,"parking or fuel")
	scene = {"x":2937,"y":6145,"cover":[],"buildings":[],"roads":[]}
	var sage := build(scene)
	check(not sage.is_empty() and sage==build(scene),"deterministic basin scrub")
	for p in sage: check(p.y<1.5,"oversize sage")
	scene.y = 5716
	check(build(scene).is_empty(),"sage outside basin")
	print("Vegetation triangles ",trees.size()/3," after exclusions ",masked.size()/3," scrub ",sage.size()/3," failures ",failures)
	quit(int(failures>0))
