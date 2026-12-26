extends SceneTree

# Independent probes on a hybrid tile. The left 250 m belong to a chart.
const Builder = preload("res://live/mesh.gd")
const SIZE := 1000.
const MB := 1048576
var failures:=0

class Boundary:
	var bounds:=Rect2(0,0,250,1000)
	var origin:=Vector2i(2902,5981)
	func base(k:Vector2i): return Vector2(k-origin)*1000.
	func installed(p:Vector2): return p.x<250.
	func height(_where:Vector2,h:float): return h
	func outside(row:Array,_a:Vector2,_b:Vector2): return [row] # all roads east of boundary

func check(ok:bool,why:String):
	if not ok:
		if failures<15: printerr("FAIL ",why)
		failures+=1

func rect(a:float,b:float,c:float,d:float):
	return [[a,b],[c,b],[c,d],[a,d]]

func fixture() -> Dictionary:
	var scene:={"heights":[],"x":2902,"y":5981,"roads":[],"buildings":[],"cover":[],"fuel":[],"streams":[]}
	for z in 65:
		for x in 65:
			scene.heights.append(850.+12.*sin(x*.8)*cos(z*.55))
	return scene

func make(scene:Dictionary,budget:=256*MB,clustered:=false) -> Dictionary:
	var builder=Builder.new()
	builder.clustered=clustered
	builder.chart=Boundary.new()
	builder.chart.origin=Vector2i(scene.x,scene.y)
	var task:=Thread.new()
	var initial:=scene.duplicate(true)
	task.start(builder.build.bind(scene,SIZE,Vector2.ZERO,budget))
	var tile:Dictionary=task.wait_to_finish()
	check(scene==initial,"builder mutated input")
	if not tile.has("error"):
		Builder.publish(tile)
		tile.surface=builder
		check(tile.cost<=budget,"overspent mesh budget")
	return tile

# Inspect triangles directly, independently of the builder's clipping and
# shading. Intersecting a pair on the shared diagonal counts as a hit.
func at(tile:Dictionary,layer:String,x:float,z:float,collision:=false) -> float:
	var data:Dictionary=tile.shapes if collision else tile.meshes
	if not data.has(layer): return -INF
	var poly:PackedVector3Array=data[layer].get_faces()
	var hit:float=-INF
	for i in range(0,poly.size(),3):
		var q=Geometry3D.ray_intersects_triangle(Vector3(x,1500,z),Vector3.DOWN,poly[i],poly[i+1],poly[i+2])
		if q!=null:hit=maxf(hit,q.y)
	return hit

func probe(tile:Dictionary,layer:String,point:Vector2,wanted:bool,collision:=false):
	var value:=at(tile,layer,point.x,point.y,collision)
	var terrain:float=tile.surface.height(point)
	var ok:=is_finite(value) and value>terrain-.01 and value<terrain+.22
	check(ok if wanted else not is_finite(value),"probe %s %s expected %s height %s terrain %s"%[layer,point,wanted,value,terrain])

func limits(tile:Dictionary,layer:String):
	if not tile.meshes.has(layer): return
	var escaped:=0
	for v in tile.meshes[layer].get_faces():
		if not v.is_finite() or v.x<249.995 or v.x>SIZE+.005 or v.z<-.005 or v.z>SIZE+.005: escaped+=1
	check(escaped==0,"%s escaped vertices %d"%[layer,escaped])

func ground_checks():
	var scene:=fixture()
	scene.cover=[["parking",rect(.1,.55,1.05,.86),[],[rect(.34,.63,.52,.81)]],["water",rect(.12,.04,1.01,.27),[],[rect(.58,.09,.8,.21)]]]
	scene.streams=[[[.14,.4],[1.,.4],7.]]
	var tile:=make(scene)
	print("Surface ",tile.get("counts")," cost ",tile.get("cost"))
	if tile.has("error"): check(false,tile.error);return
	check(not tile.shapes.has("water"),"water introduced collision")
	for layer in ["asphalt","water","paint"]: limits(tile,layer)
	for i in 12:
		var x:=271.61+i*59.1
		probe(tile,"water",Vector2(x,70.15),true)
		probe(tile,"water",Vector2(x,400.8),true)
		probe(tile,"asphalt",Vector2(x,590.65),true,true)
	for i in 4:
		probe(tile,"water",Vector2(615.7+i*47,170.1),false)
		probe(tile,"asphalt",Vector2(364.1+i*36,683.2),false,true)
	probe(tile,"water",Vector2(180,400.1),false)
	probe(tile,"asphalt",Vector2(173,712),false,true)
	check(make(scene,10000).has("error"),"underfunded tile accepted")
	var second:=make(scene)
	for key in tile.meshes:
		check(second.meshes[key].get_faces()==tile.meshes[key].get_faces(),"non-repeatable "+key)
	var blank:=make(fixture())
	check(tile.shapes.ground.get_faces()==blank.shapes.ground.get_faces(),"water or lots replaced substrate")

func flora_checks():
	var scene:=fixture()
	scene.cover=[["wood",rect(-.08,-.09,1.08,1.08),[],[rect(.66,.26,.92,.42)]],
		["parking",rect(.6,.65,.94,.92),[]],["water",rect(.31,.09,.58,.24),[]]]
	scene.streams=[[[.33,.31],[.33,.99],12.]]
	scene.roads=[[[.26,.5],[.99,.5],11.,"trunk","Road",{},0]]
	var tile:=make(scene)
	print("Woodland ",tile.get("counts")," cost ",tile.get("cost"))
	if not tile.meshes.has("detail"): check(false,"no vegetation");return
	var verts:PackedVector3Array=tile.meshes.detail.get_faces()
	limits(tile,"detail")
	var in_exclusions:=0
	var in_road:=0
	for v in verts:
		var p:=Vector2(v.x,v.z)
		if p.y>497 and p.y<503 and p.x>260 and p.x<990: in_road+=1
		for box in [Rect2(660,260,260,160),Rect2(600,650,340,270),Rect2(310,90,270,150),Rect2(324,310,12,680)]:
			if box.grow(-3.5).has_point(p): in_exclusions+=1
	print("Vegetation vertices ",verts.size()," road ",in_road," excluded ",in_exclusions)
	check(verts.size()>300 and in_road==0 and in_exclusions==0,"vegetation exclusion")
	check(not tile.shapes.has("detail"),"vegetation collision")
	var repeat:=make(scene)
	check(verts==repeat.meshes.detail.get_faces(),"random forest changed")
	var dry:=fixture()
	dry.heights.fill(800.)
	check(not make(dry).meshes.has("detail"),"unmapped Boise scrub")
	dry.y=6146
	dry.x=2934
	var arid:=make(dry)
	print("Arid counts ",arid.get("counts"))
	check(arid.counts.detail>0 and arid.counts.detail<6600,"expected sparse Great Basin scrub")
	limits(arid,"detail")
	if arid.meshes.has("detail"):
		check(arid.meshes.detail.get_aabb().size.y<1.5,"unmapped scrub grew into trees")

func mixed_cover_checks():
	var scene:=fixture()
	scene.cover=[["grass",[[1.01,.02],[1.01,.96],[.08,.96],[.08,.02]],[]],
		["parking",rect(.43,.6,.5,.75),[]],["water",rect(.3,.1,.7,.24),[]]]
	var tile:=make(scene)
	limits(tile,"paint")
	var high := -INF
	for z in [112.,167.,204.,622.,690.,718.]:
		for x in [431.,461.,489.]:
			var base:=at(tile,"water" if z<300 else "asphalt",x,z)
			var land:=at(tile,"paint",x,z)
			high=maxf(high,land-base)
	print("Land above water or parking ",high)
	check(high<=.001,"floating cover")

func driveway_checks():
	var scene:=fixture()
	var roof=rect(.69,.69,.71,.71)
	var lane:=[[.7,.6],[.7,.83]]
	var aisle:=[[.5,.6],[.5,.83]]
	scene.roads=[[lane[0],lane[1],5.,"service","",{},0],[aisle[0],aisle[1],5.,"service","",{},0]]
	scene.aisles=[aisle]
	scene.fuel=[{"point":[.7,.7],"roof":roof,"lane":lane}]
	scene.buildings=[[roof,4,100,null,-1,0,"canopy"],[rect(.76,.65,.79,.75),5,111,null,-1,0]]
	var tile:=make(scene)
	check(is_finite(at(tile,"walls",772.,711.,true)),"missing adjacent shop collision")
	for x in [695.,701.,706.]:
		probe(tile,"asphalt",Vector2(x,699.55),true,true)
		check(not is_finite(at(tile,"walls",x,699.,true)),"canopy blocks driveway")
		check(at(tile,"detail",x,699.)>tile.surface.height(Vector2(x,699.))+4.,"missing canopy")
	probe(tile,"asphalt",Vector2(505.5,704.1),true,true)
	probe(tile,"asphalt",Vector2(520.5,704.1),false,true)
	scene.streams=[[[.709,.5],[.709,.8],6.]]
	var blocked:=make(scene)
	probe(blocked,"asphalt",Vector2(708.,699.5),false,true)
	check(is_finite(at(blocked,"detail",704.,699.5)),"occluded pad lost mapped roof")

func aisle_checks():
	var scene:=fixture()
	var horizontal:=[[.31,.7],[.51,.7]]
	var vertical:=[[.429,.6],[.429,.8]]
	var diagonal:=[[.35,.65],[.45,.75]]
	var edge:=[[.999,.62],[.999,.81]]
	var split:=[[.251,.62],[.251,.81]]
	scene.aisles=[horizontal,vertical,diagonal,edge]
	for line in scene.aisles:
		scene.roads.append([line[0],line[1],5.,"service","",{},0])
	var tile:=make(scene)
	limits(tile,"paint")
	var inside:=0
	var closest:=INF
	for v in tile.meshes.paint.get_faces():
		var p:=Vector2(v.x,v.z)
		for line in scene.aisles:
			var near:=Geometry2D.get_closest_point_to_segment(p,Vector2(line[0][0],line[0][1])*SIZE,Vector2(line[1][0],line[1][1])*SIZE)
			closest=minf(closest,p.distance_to(near))
			if p.distance_to(near)<2.5: inside+=1
	print("Stripes in traffic ",inside," nearest lane center ",closest)
	check(not inside,"stripes in traffic")
	probe(tile,"asphalt",Vector2(330.5,695.),true,true)
	probe(tile,"asphalt",Vector2(994.1,696.),true,true)
	var hybrid:=fixture()
	hybrid.aisles=[split]
	hybrid.roads=[[split[0],split[1],5.,"service","",{},0]]
	var half:=make(hybrid)
	limits(half,"paint")
	probe(half,"asphalt",Vector2(256.,696.),true,true)
	probe(half,"asphalt",Vector2(246.,696.),false,true)
	var skinny:=fixture()
	skinny.cover=[["water",[[.29,.59],[.31,.59],[.51,.8],[.49,.8]],[]]]
	skinny.aisles=[horizontal]
	skinny.roads=[[horizontal[0],horizontal[1],5.,"service","",{},0]]
	var lake:=make(skinny)
	probe(lake,"asphalt",Vector2(330.5,695.),true,true)
	probe(lake,"asphalt",Vector2(401.,695.),false,true)

func cluster_checks():
	var scene:=fixture()
	scene.cover=[["wood",rect(.25,.001,.999,.997),[]]]
	for x in [.30,.31,.64,.97]:
		scene.roads.append([[x,.12],[x,.20],8.,"residential","",{},0])
	var plain:=make(scene)
	var tile:=make(scene,256*MB,true)
	var district=preload("res://live/district.gd").new({"lat":43.6,"lon":-116.2,"memory":256*MB,"quality":1})
	tile.merge({"source_ms":0,"build_ms":0,"hits":1,"version":"","year":0})
	district.ready_to_drive=true
	district.mount(district.home,tile)
	check(plain.cost==tile.cost and plain.counts==tile.counts,"clustered triangles changed")
	for layer in tile.shapes:
		check(plain.shapes[layer].get_faces()==tile.shapes[layer].get_faces(),"cluster collision "+layer)
	var groups:={}
	for item in tile.decor:
		var kind:String=item.name.get_slice("_",0)
		groups[kind]=int(groups.get(kind,0))+1
		var box:AABB=item.mesh.get_aabb()
		check(box.size.x<180 and box.size.z<180,"oversize decor cluster")
		check(item.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED,"unexpected fade")
		check(item.material_override.get_shader_parameter("layer")== (4 if kind=="detail" else 5),"material mismatch")
	print("Cluster groups ",groups)
	check(groups.get("detail",0)>8 and groups.get("furniture",0)==3,"decor not partitioned")
	for q in [1,2,0,1,0]:
		district.set_quality(q)
		for item in tile.decor:
			check(item.visibility_range_end==[district.auto_range,210.,950.][q],"stale cluster distance")
			check(item.visible==not ("--no-enhancements" in OS.get_cmdline_user_args()),"wrong visibility")
	district.free()

func pump_checks():
	var scene:=fixture()
	scene.heights.fill(800.)
	var roof=rect(.69,.695,.71,.705)
	var lane:=[[.6914,.6],[.6914,.8]]
	scene.fuel=[{"point":[.7,.7],"roof":roof,"lane":lane}]
	scene.buildings=[[roof,4,100,null,-1,0,"canopy"]]
	for x in [.6914,.7086]:
		scene.roads.append([[x,.6],[x,.8],5.,"service","",{},0])
	# Probe halfway up the columns, above the pump boxes and below the roof.
	# The asymmetric pair leaves only a narrow gap displaced from center.
	for extra in [[],[.6958,.7042],[.6965,.7044],[.6958,.7042,.7]]:
		scene.roads.resize(2)
		for x in extra:
			scene.roads.append([[x,.6],[x,.8],5.,"service","",{},0])
		var tile:=make(scene)
		var faces:PackedVector3Array=tile.meshes.detail.get_faces()
		var margin:=INF
		for v in faces:
			if v.y>=802.: continue
			for road in scene.roads:
				margin=minf(margin,absf(v.x-road[0][0]*SIZE)-2.5)
		check(margin>.19,"pump in travel lane")
		var columns:={}
		for z in [695.95,696.4,703.6,704.05]:
			var hits:=[]
			for i in range(0,faces.size(),3):
				var hit=Geometry3D.ray_intersects_triangle(Vector3(685.,803.,z),Vector3.RIGHT,faces[i],faces[i+1],faces[i+2])
				if hit!=null: hits.append(hit.x)
			hits.sort()
			check(hits.size()%2==0,"unpaired support faces")
			for i in range(1,hits.size(),2):
				var x:=snappedf((hits[i]+hits[i-1])*.5,.01)
				columns[Vector2(x,z)]=true
		print("Pump supports ",columns.size()," margin ",margin)
		check(is_finite(at(tile,"detail",700.,700.)),"lost mapped roof")
		if extra.is_empty():
			check(columns.size()==4,"missing inset island supports")
		elif extra.size()==2:
			var x:=700. if extra[0]==.6958 else 700.5
			check(columns.size()==2 and columns.has(Vector2(x,696.4)) and columns.has(Vector2(x,703.6)),"central gap column pair")
		else:
			check(columns.is_empty() and margin==INF,"island obstructs blocked center")

func _initialize():
	pump_checks()
	cluster_checks()
	aisle_checks()
	driveway_checks()
	ground_checks()
	flora_checks()
	mixed_cover_checks()
	print("M44 independent mesh failures ",failures)
	quit(int(failures>0))
