extends "res://local_landmarks.gd"

# Skyline geometry is shared by all bands. It stays visible when its footprint
# tile has streamed out. Coordinates are metres in the Seattle projection.
const NEEDLE := Vector2(-1000,277)
const WHEEL := Vector2(-494.87,1874.48)
const PEARL := Color("f3f1e8")
const INK := Color("233944")
const GLASS := Color("395263")
const CABINS := 42
const RADIUS := 23.65
var rotor: Node3D
var pods: Node3D
var phase := 0.
var cabin_parts := {}

func assemble(city: Node3D):
	name = "SeattleIcons"
	collider.free()
	for site in [NEEDLE,WHEEL]:
		var icon = get_script().new()
		icon.name = "SpaceNeedle" if site==NEEDLE else "GreatWheel"
		add_child(icon)
		icon.position = Vector3(site.x,city.elevation(site.x,site.y),site.y)
		icon.add_child(icon.collider)
		if site==NEEDLE:
			icon._needle()
		else:
			icon._wheel()
		icon.set_process(site==WHEEL)
	_streetcar(city)
	_museum(city)
	_promenade(city)
	_monorail(city)
	_flush(1450)
	set_process(false)

func _ring(y: float, radius: float, angle: float) -> Vector3:
	return Vector3(cos(angle)*radius,y,sin(angle)*radius)

func _needle():
	# Three paired legs converge at the waist. The elevator core stays
	# straight while the outside struts flare out under the saucer.
	_hit(Vector3(0,9,0),Vector3(14,18,14))
	for i in 3:
		var t := i*TAU/3.
		var cross := _ring(0,1,t+PI/2)
		for side in [-1,1]:
			var last := Vector3.ZERO
			for j in 33:
				var y := 147.*j/32.
				var radial := 4.1+13.6*pow(absf(y-88.)/88.,2.1)
				var p : Vector3 = _ring(y,radial,t)+cross*side*(1.1+radial*.15)
				if j: _rod(last,p,.83,PEARL)
				last = p
			_rod(_ring(0,2.18,t)+side*cross,_ring(151,2.18,t)+side*cross,.55,STEEL)
		for y in range(12,146,7):
			var r := 4.1+13.6*pow(absf(y-88.)/88.,2.1)
			var v := cross*(1.1+r*.15)
			_rod(_ring(y,r,t)-v,_ring(y,r,t)+v,.24,PEARL)
		_rod(_ring(131,7,t),_ring(149,17,t),.74,PEARL)
		_rod(_ring(142,10,t),_ring(149,19,t+.54),.46,PEARL)
		_rod(_ring(142,10,t),_ring(149,19,t-.54),.46,PEARL)
		for side in [-1,1]:
			var lift : Vector3 = _ring(57+i*29,3.1,t+PI/3)+cross*side*.65
			_rod(lift,lift+Vector3.UP*4,.79,Color("dda630"))
	_rod(Vector3.ZERO,Vector3.UP*151,2.,INK)
	# A spun profile preserves the sloping glass and thin lips in silhouette.
	var profile := [[0,12,GLASS],[6,13,PEARL],[7,14,PEARL],[8,0,PEARL],
		[27,0,PEARL],[27,9,PEARL],[29,13,GLASS],[31.5,13,PEARL],[32,14,PEARL],[32.4,0,PEARL],
		[144,0,PEARL],[144,7,PEARL],[148,15,PEARL],[149,20,INK],[149.7,20,GLASS],
		[152.7,21,PEARL],[153.4,21,INK],[154,18,GLASS],[157.5,20,PEARL],
		[158.5,21.3,PEARL],[159.2,21.3,GLASS],[160.8,21.3,INK],[161,17,PEARL],
		[162.5,23,PEARL],[163,23,PEARL],[166,11,PEARL],[166.8,3,PEARL],[167,0,PEARL]]
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 96:
		var a := i*TAU/96
		var b := (i+1)*TAU/96
		for j in range(1,profile.size()):
			var lo: Array = profile[j-1]
			var hi: Array = profile[j]
			if lo[1]==0 and hi[1]==0: continue
			var p := _ring(lo[0],lo[1],a)
			var q := _ring(lo[0],lo[1],b)
			var u := _ring(hi[0],hi[1],a)
			var v := _ring(hi[0],hi[1],b)
			shell.set_color(lo[2])
			if lo[1]>0:
				for pt in [p,q,u]: shell.add_vertex(pt)
			if hi[1]>0:
				for pt in [q,v,u]: shell.add_vertex(pt)
		_rod(_ring(149,20,a),_ring(153,21,a),.074,WHITE)
		_rod(_ring(158.5,21.3,a),_ring(161.5,21.8,a),.045,WHITE)
		if i%3==0: _rod(_ring(144,7,a),_ring(149,20,a),.19,WHITE)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.generate_normals()
	var top := MeshInstance3D.new()
	top.mesh = shell.commit()
	top.material_override = mat
	top.visibility_range_end = 4700
	add_child(top)
	_rod(Vector3.UP*166,Vector3.UP*174,.85,PEARL)
	_rod(Vector3.UP*174,Vector3.UP*184.4,.28,WHITE)
	for y in [170,173,176]: _rod(Vector3.UP*y,Vector3.UP*(y+.32),1.75,WHITE)
	_flush(4700)

func _wheel():
	_pier()
	# Pier 57 runs east-west. OSM 1582075567 gives the azimuth of the rim.
	_box(49,1.45,2,165,1.2,45,EARTH)
	_hit(Vector3(49,1.45,2),Vector3(165,1.2,45))
	for i in range(-32,93,5):
		_rod(Vector3(i,-6,-20),Vector3(i,3.14,-20),.49,EARTH)
	_rod(Vector3(-33,3.1,-20),Vector3(93,3.1,-20),.065,WHITE)
	_rod(Vector3(-33,2.6,-20),Vector3(93,2.6,-20),.05,WHITE)
	_flush(1300)
	var hub := Vector3.UP*29
	var mount := Node3D.new()
	add_child(mount)
	mount.rotation.y = .391
	mount.position = hub
	frame = mount.transform
	for side in [-1,1]:
		for end in [-1,1]:
			var foot := Vector3(end*12,-29,side*6)
			_rod(foot,Vector3(0,0,side*3.3),.72,PEARL)
			_rod(foot,Vector3(end*7,-15,side*5),.92,PEARL)
		_rod(Vector3(-9,-20,side*5.3),Vector3(9,-20,side*5.3),.37,PEARL)
	_rod(Vector3.FORWARD*4.3,Vector3.BACK*4.3,1.7,PEARL)
	_flush(1800)
	frame = Transform3D.IDENTITY
	rotor = Node3D.new()
	pods = Node3D.new()
	mount.add_child(rotor)
	mount.add_child(pods)
	for i in CABINS:
		var a := i*TAU/CABINS
		var b := (i+1)*TAU/CABINS
		var radial := Vector3(cos(a),sin(a),0)
		var next := Vector3(cos(b),sin(b),0)
		for side in [-1,1]:
			var offset : Vector3 = Vector3.BACK*side*1.35
			var rim : Vector3 = radial*RADIUS+offset
			_rod(rim,next*RADIUS+offset,.143,WHITE)
			_rod(radial*22+offset,next*22+offset,.108,WHITE)
			_rod(radial*22+offset,next*RADIUS+offset,.075,WHITE)
			_rod(radial*22+offset,rim,.072,WHITE)
			_rod(offset*1.55,rim,.083,WHITE)
			_rod(offset*1.55,next*22+offset,.042,WHITE)
			_rod(rim,next*RADIUS-offset,.052,PEARL)
		_rod(radial*RADIUS+Vector3.FORWARD*1.5,radial*RADIUS+Vector3.BACK*1.5,.095,INK)
	_flush(1800,rotor)
	for i in CABINS:
		_box(0,-1.42,0,1.97,1.54,2.36,GLASS,"Glazing")
		_box(0,-.54,0,2.08,.27,2.44,WHITE,"Enamel")
		_box(0,-2.27,0,1.87,.35,2.22,PEARL,"Enamel")
		for end in [-1,1]:
			_box(end*.94,-1.44,0,.095,1.6,2.39,INK,"Enamel")
			_box(0,-1.44,end*1.19,.068,1.55,.06,WHITE,"Enamel")
	cabin_parts = batches.duplicate()
	_flush(1800,pods)
	_process(0.)

func _process(delta: float):
	if not rotor: return
	var camera := get_viewport().get_camera_3d()
	if delta and camera and position.distance_squared_to(camera.global_position)>1500.*1500.: return
	phase = fmod(phase+delta*TAU/180.,TAU)
	rotor.rotation.z = phase
	# A suspended cabin follows the rim while remaining level under gravity.
	for view in pods.get_children():
		var mesh: MultiMesh = view.multimesh
		var count := mesh.instance_count/CABINS
		for i in CABINS:
			var a := phase+i*TAU/CABINS
			for j in count:
				var index := i*count+j
				var pose: Transform3D = cabin_parts[view.name][index][0]
				pose.origin += Vector3(cos(a),sin(a),0)*RADIUS
				mesh.set_instance_transform(index,pose)

func _monorail(city: Node3D):
	# Interpolate the twin guideways between Seattle Center and Westlake.
	var path := Curve2D.new()
	for p in [[-1046,196],[-963,190],[-948,191],[-930,196],[-915,204],[-902,215],[-890,232],[-883,251],[-881,270],[-881,378],[-879,414],[-871,446],[-854,483],[-832,512],[-814,530],[-142,1119],[-114,1150],[-59,1238]]:
		path.add_point(Vector2(p[0],p[1]))
	# Move supports clear of the mapped roadway and cross streets. Each
	# change maps a nominal station to [station, lateral offset] in metres.
	var shifts := {180:[175,0],210:[200,-2],270:[265,0],300:[300,-2],330:[330,-2],
		360:[360,-4],390:[400,2],450:[455,2],870:[875,0],1200:[1195,0],
		1260:[1265,0],1320:[1315,0],1350:[1350,2],1380:[1375,2],1410:[1405,0],1440:[1440,-2]}
	var supports := {}
	for station in range(30,int(path.get_baked_length()),30):
		var pier: Array = shifts.get(station,[station,0])
		supports[pier[0]] = pier[1]
	var last := Vector3.ZERO
	for i in range(0,int(path.get_baked_length()),5):
		var p := path.sample_baked(i)
		var at := Vector3(p.x,city.elevation(p.x,p.y)+7.7,p.y)
		if i:
			var z := (at-last).normalized()
			var x := Vector3.UP.cross(z).normalized()
			frame = Transform3D(Basis(x,z.cross(x),z),(at+last)/2.)
			for side in [-1,1]:
				_box(side*1.92,0,0,.9,1.58,5.15,Color("adaea6"),"Enamel")
				_box(side*1.92,.8,0,.81,.09,5.15,STEEL,"Enamel")
			if i in supports:
				var shift: float = supports[i]
				_box(shift*.5,-1.25,0,5.35+absf(shift),1.05,1.15,Color("989995"),"Enamel")
				_box(shift,-5,0,1.12,7.6,1.08,Color("aaa9a2"),"Enamel")
		last = at

func _pier():
	# North facade of the wooden pier shed, coordinates relative to the hub.
	_box(77,6.4,4.8,110,9.8,27,Color("883728"))
	_hit(Vector3(77,6.4,4.8),Vector3(110,9.8,27))
	for side in [-1,1]:
		_box(77,13.05,4.8+side*7.1,112,.48,14.85,Color("4e5455"),"Enamel",Basis(Vector3.RIGHT,.24*side))
		for i in 56:
			_box(22+i*2,13.31,4.8+side*7.1,.075,.08,14.86,Color("797d7c"),"Enamel",Basis(Vector3.RIGHT,.24*side))
	for i in 22:
		var x := 24.5+5*i
		_box(x,7,-8.84,4.2,4.55,.22,GLASS,"Glazing")
		_box(x,5.92,-9.07,4.6,.14,.15,WHITE,"Enamel")
		for j in 5:
			_box(x+j-2,7,-9, .11,4.79,.13,PEARL,"Enamel")
		_box(x-2.5,6.8,-9.05,.29,8.95,.44,EARTH)
	_box(77,10.96,-9.4,111,.44,.7,WHITE,"Enamel")
	_box(77,5.5,-10.53,111,.18,3.65,Color("356954"),"Enamel",Basis(Vector3.RIGHT,-.16))
	_box(80,12,-9.6,40,3.42,.39,Color("90281f"))
	_text("M I N E R S   L A N D I N G",Vector3(80,12,-9.86),1.99,PEARL,PI)
	get_child(-1).visibility_range_end = 380
	_box(132.1,7,4.8,.6,8.8,24,Color("8b3623"))
	_text("PIER   57",Vector3(132.6,8,4.8),2.15,PEARL,PI/2)
	_flush(1100)

func _promenade(city: Node3D):
	# Separate concrete walk, two-way cycle path and rail on the bay side.
	var path := Curve2D.new()
	for pair in [[-407,1731],[-395,1747],[-380,1771],[-352,1817],[-308,1886],[-286,1924],[-260,1967],[-242,1997]]:
		path.add_point(Vector2(pair[0],pair[1]))
	for i in range(0,int(path.get_baked_length()),3):
		var at := path.sample_baked_with_rotation(i)
		var cross := at.y
		var p := at.origin+cross*9.
		var forward := Vector3(at.x.x,0,at.x.y)
		var side := Vector3(cross.x,0,cross.y)
		var curb := at.origin+cross*7.
		var q := curb+at.x*1.5
		var r := curb-at.x*1.5
		var y: float = city.elevation(curb.x,curb.y)+.145
		var grade: float = (city.elevation(q.x,q.y)-city.elevation(r.x,r.y))/3.
		var up := (Vector3.UP-grade*forward).normalized()
		frame = Transform3D(Basis(side,up,side.cross(up)),Vector3(p.x,y,p.y))
		_box(4.9,-.27,0,10,.62,3.14,Color("cec5af"))
		_box(2.25,.063,0,3.4,.042,3.1,Color("596969"),"Enamel")
		_box(2.25,.088,0,.073,.014,1.2,GOLD,"Enamel")
		for x in [.55,3.93]:
			_box(x,.088,0,.09,.017,3.04,WHITE,"Enamel")
		_box(9.68,.62,0,.115,1.24,.115,STEEL,"Enamel")
		for h in [.4,.77,1.16]:
			_box(9.68,h,0,.064,.063,3.07,STEEL,"Enamel")
		if i%24==0:
			_rod(Vector3(5,0,0),Vector3(5,5.7,0),.084,STEEL)
			_box(5,5.8,0,.42,.34,.42,PEARL,"Lighting")
			_box(5,6.04,0,.66,.14,.66,STEEL,"Enamel")
		if i%18==0:
			_box(6,.34,0,1.1,.7,2.62,Color("946a48"))
			for j in 19:
				var stem := Vector3(6,.61,-1.19+.13*j)
				_rod(stem,stem+Vector3(.48*sin(j),.59+.24*cos(j),.07),.105,Color("678040"))
	_flush(850)
	frame = Transform3D.IDENTITY

func _museum(city: Node3D):
	# Bent metal skins above the irregular museum footprint. Vary the bend
	# of each strip along the length of the building and highlight its seam.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in [[-923,146,36,29,23,"b24d3e"],[-909,181,24,33,20,"96a8b2"],
			[-933,195,21,23,21,"65528b"],[-933,164,24,26,26,"b99862"]]:
		var center := Vector3(piece[0],city.elevation(piece[0],piece[1])+7.,piece[1])
		var color := Color(piece[5])
		for i in 48:
			var band := color.lightened(.087*sin(i*2.3))
			for j in 13:
				var pts := []
				for k in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
					var a : float = TAU*(i+k.x)/48.
					var t : float = (j+k.y)*PI/26.
					var radius := cos(t)*(.94+.059*cos(4*a+t))
					pts.append(center+Vector3(piece[2]*radius*cos(a),
						(piece[4]+4.*cos(3*a+t)*radius)*sin(t),piece[3]*radius*sin(a)))
				surface.set_color(band)
				for index in [0,1,2,2,3,0]: surface.add_vertex(pts[index])
				if i%2==0: _rod(pts[0],pts[3],.044,band.darkened(.32))
	var mesh := MeshInstance3D.new()
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.vertex_color_is_srgb = true
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	metal.roughness = .36
	metal.metallic = .45
	surface.generate_normals()
	mesh.mesh = surface.commit()
	mesh.material_override = metal
	mesh.visibility_range_end = 1350
	add_child(mesh)
	_flush(760)

func _streetcar(city: Node3D):
	# Simplified OSM ways 34743863 and 170853813. Railheads are flush
	# with the street and share its terrain, without separate wheel collision.
	var paths := [
		[[-165,642],[-171,588],[-180,521],[-181,485],[-182,353],[-183,260],[-181,251],
		[-177,244],[-165,237],[-115,241],[-100,236],[-94,229],[-91,220],[-90,-34],
		[-88,-173],[-82,-304],[-72,-316],[-57,-321],[13,-320],[115,-324],[167,-382]],
		[[168,-393],[120,-332],[98,-324],[-178,-324],[-188,-319],[-194,-312],[-196,-295],
		[-190,-261],[-191,-163],[-192,-14],[-190,55],[-191,226],[-192,366],[-195,485],
		[-188,542],[-176,628]]]
	for points in paths:
		var path := Curve2D.new()
		for p in points: path.add_point(Vector2(p[0],p[1]))
		var last := Vector3.ZERO
		for i in range(0,int(path.get_baked_length()),2):
			var p := path.sample_baked(i)
			var v := Vector3(p.x,city.elevation(p.x,p.y),p.y)
			if i:
				var z := (v-last).normalized()
				var x := Vector3.UP.cross(z).normalized()
				frame = Transform3D(Basis(x,z.cross(x),z),(v+last)*.5)
				for side in [-1,1]:
					_box(side*.72,.006,0,.13,.018,2.02,Color("302e2d"),"Enamel")
					_box(side*.749,.019,0,.052,.011,2.02,Color("a6a39b"),"Enamel")
				if i%26==0:
					frame = Transform3D.IDENTITY
					var a := path.sample_baked(i-26)
					_rod(Vector3(a.x,city.elevation(a.x,a.y)+5.65,a.y),v+Vector3.UP*5.65,.024,STEEL)
			last = v
	frame = Transform3D.IDENTITY
	_flush(1200)
