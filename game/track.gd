extends Node3D

# One clockwise capsule. The road and verge share boundary vertices, and
# the same triangles feed both the renderer and Jolt.
const ROAD := Color("505358")
const ROCK := Color("c5ab88")
const GRASS := Color("788741")
const WHITE := Color("fbf9e9")
const GOLD := Color("ffbe3a")
const INK := Color("343740")
const ARC := 96

var road_material:StandardMaterial3D
var paved := SurfaceTool.new()
var soil := SurfaceTool.new()
var paint := SurfaceTool.new()
var skyline := SurfaceTool.new()
var boxes: Array[Transform3D] = []
var colors: Array[Color] = []
var needles: Array[Transform3D] = []
var greens: Array[Color] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 712346
	for batch in [paved, soil, paint, skyline]:
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
	_straights()
	_bend(-1)
	_bend(1)
	_finish(paved, "asphalt", true)
	_finish(soil, "dirt", true)
	_finish(paint, "paint")
	_mountains()
	_finish(skyline, "ridges")
	_furniture()
	_boundary()
	_fence(14,-34,16)
	_fence(-14,-98,13)
	_fence(-14,12,21)
	_forest()
	_instances(BoxMesh.new(), boxes, colors)
	var fir := CylinderMesh.new()
	fir.top_radius = 0.0
	fir.bottom_radius = 0.5
	fir.height = 1.0
	fir.radial_segments = 7
	fir.rings = 0
	_instances(fir, needles, greens)

func _finish(batch: SurfaceTool, label: String, physical := false) -> void:
	batch.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.96
	if label=="asphalt": road_material = material
	if physical:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.16
		noise.fractal_octaves = 4
		var grain := noise.get_image(256, 256)
		var tex := Gradient.new()
		tex.colors = PackedColorArray([Color("b3b3b3"), Color.WHITE])
		for x in 256:
			for y in 256:
				grain.set_pixel(x,y,tex.sample(grain.get_pixel(x,y).r))
		grain.generate_mipmaps()
		material.albedo_texture = ImageTexture.create_from_image(grain)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var visual := MeshInstance3D.new()
	visual.name = label
	visual.mesh = batch.commit()
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	if physical:
		var body := StaticBody3D.new()
		body.set_meta("surface", label)
		var collider := CollisionShape3D.new()
		collider.shape = visual.mesh.create_trimesh_shape()
		body.add_child(collider)
		add_child(body)

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	# Clockwise when seen from above.
	if (b-a).cross(c-a).y > 0:
		var tmp := b
		b = c
		c = tmp
	st.set_color(tint)
	for p in [a,b,c]:
		st.set_uv(Vector2(p.x,p.z) * (0.11 if st == paved else 0.025))
		st.add_vertex(p)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_tri(st,a,b,c,tint)
	_tri(st,c,d,a,tint)

func _height(x: float, z: float) -> float:
	var weight := 1.0 - smoothstep(6.0, 36.0, absf(x-120.0))
	return weight * 10.0 * (1.0 - smoothstep(30.0,100.0,absf(z)))

func _pt(x: float, z: float, offset: float) -> Vector3:
	return Vector3(x,_height(x,z)+offset,z)

func _strip(st: SurfaceTool, x: float, end: float, z: float, to: float, tint: Color) -> void:
	var h := 0.018 if st == paint else 0.0
	_quad(st,_pt(x,z,h),_pt(end,z,h),_pt(end,to,h),_pt(x,to,h),tint)

func _straights() -> void:
	var edges := [-540.,-65.,-10.,-6.,6.,10.,65.,84.,96.,104.,110.,114.,126.,130.,136.,144.,156.,660.]
	for z in range(-110,110,2):
		var junction := z >= -56 and z < -44
		for j in range(edges.size()-1):
			var x: float = edges[j]
			var end: float = edges[j+1]
			if x == -6 or x == 114 or (junction and x >= -65 and x < 65):
				_strip(paved,x,end,z,z+2,ROAD)
			else:
				var gravel := x in [-10.,6.,110.,126.] or (x >= -65 and x < 65 and z in [-58,-44])
				_strip(soil,x,end,z,z+2, ROCK if gravel else GRASS)
		for x in [0,120]:
			if junction and x == 0:
				continue
			for offset in [-5.64,5.64]:
				_strip(paint,x+offset-0.08,x+offset+0.08,z,z+2,WHITE)
			for offset in [-0.15,0.15]:
				_strip(paint,x+offset-0.07,x+offset+0.07,z,z+2,GOLD)
	for side in [-1,1]:
		for offset in [-5.64,5.64,0.0]:
			_strip(paint,6*side,65*side,-50+offset-0.09,-50+offset+0.09,GOLD if offset == 0 else WHITE)
		_strip(paint,side*7,side*7.6,-50,-50+side*5.6,WHITE)

func _polar(side: int, i: int, radius: float, offset := 0.0) -> Vector3:
	var angle := PI*i/ARC
	var bank := 0.0
	if side > 0:
		bank = sin(angle)**2 * clampf(radius-54.0,0,12)*0.095*(1-smoothstep(66,84,radius))
	var p := Vector3(60+radius*cos(angle),bank+offset,side*(110+radius*sin(angle)))
	if i == ARC or i == 0:
		p.z = side*110
	return p

func _ring(st: SurfaceTool, side: int, i: int, radius: float, end: float, tint: Color) -> void:
	var h := 0.018 if st == paint else 0.0
	_quad(st,_polar(side,i,radius,h),_polar(side,i+1,radius,h),
		_polar(side,i+1,end,h),_polar(side,i,end,h),tint)

func _bend(side: int) -> void:
	for i in ARC:
		_tri(soil,Vector3(60,0,110*side),_polar(side,i,50),_polar(side,i+1,50),GRASS)
		_ring(soil,side,i,50,54,ROCK)
		_ring(paved,side,i,54,66,ROAD)
		_ring(soil,side,i,66,70,ROCK)
		_ring(soil,side,i,70,84,GRASS)
		_ring(soil,side,i,84,600,GRASS)
		for r in [54.36,65.64,59.85,60.15]:
			_ring(paint,side,i,r-0.08,r+0.08,GOLD if absf(r-60)<1 else WHITE)

func _instances(mesh: Mesh, transforms: Array[Transform3D], tints: Array[Color]) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
		batch.set_instance_color(i,tints[i])
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = batch
	visual.material_override = material
	add_child(visual)

func _box(at: Vector3, size: Vector3, tint: Color, yaw := 0., solid := false) -> void:
	var orientation := Basis(Vector3.UP,yaw)
	boxes.append(Transform3D(orientation.scaled_local(size),at))
	colors.append(tint)
	if solid:
		var body := StaticBody3D.new()
		body.set_meta("surface","asphalt")
		var shape := BoxShape3D.new()
		shape.size = size
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		body.transform = Transform3D(orientation,at)
		add_child(body)

func _furniture() -> void:
	_box(Vector3(-6.2,0.09,-13),Vector3(0.4,0.18,46),Color("ded6c7"),0,true)
	_box(Vector3(-3,0.53,-83),Vector3(4.6,1.06,0.8),Color("e75e1b"),0,true)
	for i in 5:
		_box(Vector3(-5+i,0.6,-83),Vector3(0.49,0.5,0.82),WHITE)
	for x in [-7.1,7.1,112.9,127.1]:
		for z in range(-108,109,18):
			if x < 100 and absf(z+50) < 9:
				continue
			_post(_pt(x,z,0))
	for side in [-1,1]:
		for i in range(4,ARC,8):
			_post(_polar(side,i,53))
			var p := _polar(side,i,68)
			_post(p)
			var yaw: float = -side*PI*i/ARC
			var basis := Basis(Vector3.UP,yaw)
			_box(p+Vector3.UP*1.13,Vector3(0.14,0.54,0.14),INK,0,true)
			_box(p+Vector3.UP*2.0,Vector3(0.12,1.35,1.0),GOLD,yaw,true)
			for j in range(-3,4):
				var shift := Vector3(0,j*0.14,0.18-absf(j)*0.13)
				_box(p+Vector3.UP*2.0+basis*shift,Vector3(0.14,0.16,0.33),INK,yaw)

func _post(base: Vector3) -> void:
	_box(base+Vector3.UP*0.43,Vector3(0.18,0.86,0.18),WHITE,0,true)
	_box(base+Vector3.UP*0.71,Vector3(0.195,0.22,0.195),INK)
	_box(base+Vector3.UP*0.74,Vector3(0.2,0.09,0.2),GOLD)

func _boundary() -> void:
	# Keep high-speed excursions on solid terrain, well before the distant ridges.
	for side in [-1,1]:
		_box(Vector3(60+side*315,1,0),Vector3(1,2,580),INK,0,true)
		_box(Vector3(60,1,side*290),Vector3(630,2,1),INK,0,true)
		for i in range(-280,281,16):
			_box(Vector3(60+side*315,1.4,i),Vector3(1.04,0.45,8),GOLD)
			_box(Vector3(60+i,1.4,side*290),Vector3(8,0.45,1.04),GOLD)

func _fence(x: float, start: float, count: int) -> void:
	for i in count+1:
		var p := Vector3(x,0.68,start+i*3)
		_box(p,Vector3(0.19,1.36,0.19),Color("664f38"),0,true)
	for h in [0.5,1.08]:
		var p := Vector3(x,h,start+count*1.5)
		_box(p,Vector3(0.13,0.17,count*3),Color("916b47"),0,true)

func _forest() -> void:
	for i in 1250:
		var x := rng.randf_range(-265,385)
		var z := rng.randf_range(-340,340)
		var radius := Vector2(x-60,maxf(0,absf(z)-110)).length()
		if absf(radius-60) < 18 or (absf(z+50) < 14 and absf(x)<80):
			continue
		if radius < 60 and x < 43:
			continue
		var p := _pt(x,z,-0.25)
		var h := rng.randf_range(5,18)
		var shade := Color("083835").lerp(Color("798336"),rng.randf())
		_box(p+Vector3.UP*h*0.24,Vector3(h*0.024,h*0.5,h*0.024),Color("604837"),0,absf(x-60)<312 and absf(z)<288)
		var spread := rng.randf_range(0.75,1.3)
		for level in 3:
			var width := h*(0.38-0.06*level)*spread
			needles.append(Transform3D(Basis.from_scale(Vector3(width,h*0.48,width)),
				p+Vector3.UP*h*(0.44+level*0.16)))
			greens.append(shade.lightened(level*0.04))

func _mountains() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.004
	noise.fractal_octaves = 5
	var rows: Array[PackedVector3Array] = []
	for j in 13:
		var row := PackedVector3Array()
		for i in 192:
			var a := TAU*i/192
			var r := 345+j*42.0
			var x := cos(a)*r
			var z := sin(a)*r
			var relief := absf(noise.get_noise_2d(x,z))
			var y := (j/12.0)**1.45 * (112 + relief*210) - 8
			row.append(Vector3(60+x,y,z))
		rows.append(row)
	for j in 12:
		for i in 192:
			var k := (i+1)%192
			var a := rows[j][i]
			var b := rows[j][k]
			var c := rows[j+1][k]
			var d := rows[j+1][i]
			var tone := Color("507064").lerp(Color("8391a2"),smoothstep(10,118,a.y))
			tone = tone.lerp(Color("e8eff4"), smoothstep(108,170,a.y))
			_quad(skyline,a,b,c,d,tone)
