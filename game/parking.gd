extends Node3D

# Parked cars use shared meshes and only occupy unobstructed, paved stalls.
var cars: Array[ArrayMesh] = []
var poses := [[],[],[],[],[],[]]
var clearance := {}
var body: StaticBody3D
const PALETTE := ["b9c2ca","7d2422","f1eee7","445362","293039","2a5274"]

func _ready() -> void:
	for i in PALETTE.size():
		var parts := SurfaceTool.new()
		parts.begin(Mesh.PRIMITIVE_TRIANGLES)
		var coat := Color(PALETTE[i])
		var upper := 1.45 if i%2 else 1.69
		var rubber := Color("171b20")
		box(parts,Vector3(0,.57,0),Vector3(1.84,.67,4.39),coat)
		box(parts,Vector3(0,.23,0),Vector3(1.63,.23,4.1),rubber)
		var depth := 2.12 if i%2 else 2.95
		var middle := Vector3(0,.86,.39)
		var rise := Vector3.UP*(upper-.86)
		var w := Vector3.RIGHT*.885
		var d := Vector3.BACK*(depth*.5)
		for s in [1.,-1.]:
			var v: Vector3 = s*w
			var z: Vector3 = s*d
			face(parts,middle+v+d,middle+v-d,middle+.83*v-.73*d+rise,middle+.83*v+.73*d+rise,Color("253947"))
			face(parts,middle+w+z,middle-w+z,middle-.83*w+.73*z+rise,middle+.83*w+.73*z+rise,Color("2c4350"))
			for j in [-1.,1.]:
				if get_parent().seattle:
					tire(parts,Vector3(.84*s,.32,1.39*j),s)
				else:
					box(parts,Vector3(.83*s,.27,1.39*j),Vector3(.24,.54,.57),rubber)
					box(parts,Vector3(.95*s,.27,1.39*j),Vector3(.04,.32,.33),Color("89898c"))
			if get_parent().seattle:
				box(parts,Vector3(0,.47,2.21*s),Vector3(.47,.21,.035),Color("e3dfcc"))
				box(parts,Vector3(0,.31,2.22*s),Vector3(1.8,.12,.05),rubber)
				box(parts,Vector3(.96*s,.99,-.62),Vector3(.23,.12,.2),coat)
				box(parts,Vector3(.91*s,.77,.43),Vector3(.06,.05,.25),Color("bebec2"))
			box(parts,Vector3(.62*s,.66,2.21),Vector3(.45,.16,.04),Color("ad2123"))
			box(parts,Vector3(.62*s,.66,-2.21),Vector3(.45,.16,.04),Color("ebe7cd"))
		box(parts,middle+rise,Vector3(1.53,.095,depth*.76),coat)
		parts.generate_normals()
		var mesh := parts.commit()
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(0,mat)
		cars.append(mesh)
	for road in get_parent().data.roads:
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			var pad: float = road.width/2+3.2
			var lo := ((a.min(b)-Vector2.ONE*pad)/40).floor()
			var hi := ((a.max(b)+Vector2.ONE*pad)/40).floor()
			for x in range(int(lo.x),int(hi.x)+1):
				for y in range(int(lo.y),int(hi.y)+1):
					var key := Vector2i(x,y)
					if not clearance.has(key): clearance[key]=[]
					clearance[key].append([a,b,pad])

func tire(st: SurfaceTool, p: Vector3, side: float):
	var lip := p+Vector3.RIGHT*.12*side
	for i in 14:
		var a := Vector3.UP.rotated(Vector3.RIGHT,i*TAU/14.)
		var b := Vector3.UP.rotated(Vector3.RIGHT,(i+1)*TAU/14.)
		var black := Color("171b20")
		face(st,p+a*.32,p+b*.32,lip+b*.32,lip+a*.32,black)
		face(st,lip+a*.32,lip+b*.32,lip+b*.19,lip+a*.19,black)
		face(st,lip+a*.19,lip+b*.19,lip+b*.045,lip+a*.045,Color("a3a6a9") if i%2 else Color("434547"))

func face(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,tone: Color):
	st.set_color(tone)
	for point in [a,b,c,c,d,a]: st.add_vertex(point)

func box(st: SurfaceTool,p: Vector3,size: Vector3,tone: Color):
	var axis := [Vector3.RIGHT*size.x*.5,Vector3.UP*size.y*.5,Vector3.BACK*size.z*.5]
	for i in 3:
		var a: Vector3 = axis[i-1]
		var b: Vector3 = axis[(i+1)%3]
		for s in [1.,-1.]:
			var c: Vector3 = p+s*axis[i]
			face(st,c-a-b,c+a-b,c+a+b,c-a+b,tone)

func park(p: Vector2,axis: Vector2,poly: PackedVector2Array):
	var r := absi(hash(p))
	if r%100>53: return
	if (get_parent().elko or get_parent().seattle) and get_parent().roads._occupied(p,"",3.2): return
	for edge in clearance.get(Vector2i((p/40).floor()),[]):
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p,edge[0],edge[1]))<edge[2]: return
	for i in [-1.,1.]:
		for j in [-1.,1.]:
			if not Geometry2D.is_point_in_polygon(p+axis*2.25*i+axis.orthogonal()*j,poly): return
	var pose := Transform3D(Basis(Vector3.UP,atan2(axis.x,axis.y)+(PI if r%2 else 0.0)),Vector3(p.x,get_parent().elevation(p.x,p.y),p.y))
	poses[r%6].append(pose)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.82,1.38,4.35)
	collider.shape = shape
	collider.transform = pose.translated(Vector3.UP*.69)
	if not body: body = StaticBody3D.new()
	body.add_child(collider)

func flush(tile: Node3D):
	# Commit a local compound shape once instead of rebuilding all parked cars.
	if body:
		tile.add_child(body)
		body = null
	for i in poses.size():
		if poses[i].is_empty(): continue
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.mesh = cars[i]
		m.instance_count = poses[i].size()
		for j in poses[i].size(): m.set_instance_transform(j,poses[i][j])
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.visibility_range_end = 295
		tile.add_child(node)
		poses[i].clear()
