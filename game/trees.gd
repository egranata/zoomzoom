extends Node3D

# All districts share two sets of procedural branch geometry per vegetation
# layer. Only transforms, tint and trunk collision vary from tile to tile.
const FIR := 0
const COTTONWOOD := 1
const DETAIL := 435.0
const HEIGHT := 11.0
var models: Array[ArrayMesh] = []
var distant: Array[ArrayMesh] = []
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	for species in [FIR,COTTONWOOD]:
		rng.seed = 2049 + species
		models.append(_tree(species))
		distant.append(_far_tree(species))

# Paint a single reusable branch cutout from forked twigs and leaf clumps.
# A spray starts at bottom center and grows upward along the branch axis.
func _dab(image: Image, p: Vector2, radius: Vector2, color: Color) -> void:
	for y in range(maxi(0,ceili(p.y-radius.y)),mini(192,floori(p.y+radius.y)+1)):
		var w := radius.x*sqrt(maxf(0.0,1.0-((y-p.y)/radius.y)**2))
		for x in range(maxi(0,ceili(p.x-w)),mini(192,floori(p.x+w)+1)):
			image.set_pixel(x,y,color)

func _stroke(image: Image, a: Vector2, b: Vector2, tint: Color) -> void:
	var n := maxi(1,ceili(a.distance_to(b)))
	for i in n:
		var p := a.lerp(b,float(i)/n)
		if p.x>=0 and p.y>=0 and p.x<192 and p.y<192:
			image.set_pixel(int(p.x),int(p.y),tint)

func _spray(species: int) -> Texture2D:
	var image := Image.create(192,192,false,Image.FORMAT_RGBA8)
	var fir := species==FIR
	var base := Vector2(96,191)
	var tip := Vector2(95,14)
	_stroke(image,base,tip,Color("594635"))
	var dark := Color("1e4937") if fir else Color("47632a")
	var light := Color("7b9657") if fir else Color("b2c858")
	for i in 35:
		var t := float(i)/35
		var sign_x := 1 if i%2==0 else -1
		var width := 78.0*(1.0-t*0.93) if fir else 73.0*sqrt(1.0-(t*2-1)**2)
		var start := base.lerp(tip,t)
		var end := start+Vector2(sign_x*width*rng.randf_range(.6,1.08),-rng.randf_range(9,31))
		end.y = maxf(end.y,11.0)
		_stroke(image,start,end,dark)
		for j in 18:
			var u := float(j)/18
			var center := start.lerp(end,u)
			var tw := center+Vector2(sign_x*rng.randf_range(-4,7),rng.randf_range(-17,11))
			var shade := dark.lerp(light,rng.randf_range(.06,.56)+.26*t+.11*u)
			if fir:
				_stroke(image,center,tw,shade)
				for k in 6:
					var p := center.lerp(tw,k/6.0)
					_stroke(image,p,p+Vector2(rng.randf_range(-5,5),rng.randf_range(-7,4)),shade)
			else:
				_dab(image,tw,Vector2(4.7,5.7),shade.darkened(.24))
				_dab(image,tw+Vector2(0,-1),Vector2(4,4.1),shade)
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _material(texture: Texture2D = null) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .96
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if texture:
		mat.albedo_texture = texture
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = .35
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.backlight_enabled = true
		mat.backlight = Color("343b26")
	return mat

func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int) -> void:
	var axis := a.direction_to(b)
	var across := axis.cross(Vector3.FORWARD if absf(axis.z)<.9 else Vector3.RIGHT).normalized()
	for i in sides:
		var n := across.rotated(axis,TAU*i/sides)
		var m := across.rotated(axis,TAU*(i+1)/sides)
		st.set_color(Color("70553c").darkened(rng.randf_range(0,.24)))
		st.set_normal((n+m).normalized())
		for p in [a+n*r0,a+m*r0,b+m*r1,b+m*r1,b+n*r1,a+n*r0]:
			st.add_vertex(p)

func _frond(st: SurfaceTool, root: Vector3, tip: Vector3, across: Vector3, tone: float) -> void:
	var outward := (tip-root).normalized()
	var n := outward.cross(across).normalized()
	if n.y<0: n = -n
	st.set_normal((n+Vector3.UP*.5).normalized())
	st.set_color(Color(tone,tone,tone))
	for corner in [Vector2(0,1),Vector2(0,0),Vector2(1,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]:
		st.set_uv(corner)
		st.add_vertex(root.lerp(tip,1-corner.y)+across*(corner.x-.5))

func _tree(species: int) -> ArrayMesh:
	var bark := SurfaceTool.new()
	var crown := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	crown.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fir := species==FIR
	_tube(bark,Vector3.DOWN*.2,Vector3.UP*2.6,.235,.165,9)
	_tube(bark,Vector3.UP*2.6,Vector3.UP*(10.9 if fir else 8.9),.165,.038,7)
	# Golden-angle phyllotaxis avoids repetitive horizontal rings.
	for i in (68 if fir else 14):
		var d := Vector3.RIGHT.rotated(Vector3.UP,i*2.39996+rng.randf_range(-.24,.24))
		var cross := d.cross(Vector3.UP)
		if fir:
			var t := i/68.0
			var branch := Vector3.UP*(2.05+t*8.15)
			var radius := (.4+2.35*(1-t))*rng.randf_range(.78,1.09)
			var rise := lerpf(-.32,.95,t)+rng.randf_range(-.2,.37)
			var end := branch+d*radius+Vector3.UP*rise
			if i<36:
				_tube(bark,branch,branch.lerp(end,.65),.058,.013,3)
			var tone := rng.randf_range(.79,.95)+.05*t
			_frond(crown,branch,end,cross*radius*.94,tone)
			_frond(crown,branch,end+Vector3.UP*.22,Vector3.UP*(radius*.47+.35),tone)
			_frond(crown,branch.lerp(end,.34),end+Vector3.UP*.66,(cross*.75+Vector3.UP*.4)*radius,tone)
		else:
			var t := i/14.0
			var branch := Vector3.UP*(2.2+t*5.2)
			var radius := rng.randf_range(1.7,2.85)*(1-t*.56)
			var fork := branch+d*radius*.58+Vector3.UP*rng.randf_range(1.2,2.1)
			_tube(bark,branch,fork,.115-t*.055,.05,5)
			for j in 3:
				var tip := fork+d*radius*.41+cross*(j-1)*.72+Vector3.UP*rng.randf_range(.4,1.28)
				_tube(bark,fork,tip,.05,.018,3)
				for k in 4:
					var side := d.rotated(Vector3.UP,k*PI*.5+rng.randf_range(-.4,.4))
					var top := tip+Vector3.UP*rng.randf_range(1.15,2.4)+side*rng.randf_range(.52,1.45)
					var w := side.cross(Vector3.UP)*rng.randf_range(1.75,2.55)
					_frond(crown,tip-Vector3.UP*.5,top,w,rng.randf_range(.77,1.0))
	var model := ArrayMesh.new()
	bark.set_material(_material())
	bark.commit(model)
	crown.set_material(_material(_spray(species)))
	crown.commit(model)
	return model

func _far_tree(species: int) -> ArrayMesh:
	# Small opaque lobes keep distant foliage from shimmering at subpixel size.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(st,Vector3.ZERO,Vector3.UP*5,.22,.12,4)
	var fir := species==FIR
	var tint := Color("48683c") if fir else Color("819b3e")
	for j in (4 if fir else 6):
		var direction := Vector3.RIGHT.rotated(Vector3.UP,j*2.4)
		var c := Vector3.UP*(3.55+1.64*j) if fir else Vector3.UP*(6.4+.55*j)+direction*1.55
		var r := 2.55-.46*j if fir else 2.32
		var top := c+Vector3.UP*(3.0 if fir else 2.6)
		var bottom := c-Vector3.UP*(.64 if fir else 2.2)
		for i in 6:
			var a := c+direction.rotated(Vector3.UP,i*TAU/6)*r
			var b := c+direction.rotated(Vector3.UP,(i+1)*TAU/6)*r
			st.set_normal((a+b-c*2+Vector3.UP*2).normalized())
			st.set_color(tint.darkened(rng.randf_range(0,.2)))
			for p in [a,b,top,b,a,bottom]:
				st.add_vertex(p)
	st.set_material(_material())
	return st.commit()

func _batch(mesh: ArrayMesh, poses: Array, colors: Array, suffix: String, far: bool) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for i in poses.size():
		multi.set_instance_transform(i,poses[i])
		multi.set_instance_color(i,colors[i])
	var view := MultiMeshInstance3D.new()
	view.name = ("GroveFar" if far else "Grove")+suffix
	view.multimesh = multi
	view.visibility_range_begin = DETAIL if far else 0.0
	view.visibility_range_end = 1850.0 if far else DETAIL
	if far:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile_parent.add_child(view)

var tile_parent: Node3D

func build(ids: Array, suffix: String, tile: Node3D) -> void:
	tile_parent = tile
	if ids.is_empty():
		return
	var district := get_parent()
	var poses := [[],[]]
	var colors := [[],[]]
	var faces := PackedVector3Array()
	for id in ids:
		var xy: Array = id if id is Array else district.data.trees[int(id)]
		if district.stream.blocked_trees.has(Vector2(xy[0],xy[1])): continue
		var base := Vector3(xy[0],district.elevation(xy[0],xy[1])-.10,xy[1])
		if not district.elko and Vector2(base.x-3613.4,base.z+4271.83).length()<6: continue
		if not district.elko and Vector2(base.x-2846.97,base.z+4613.08).length()<2: continue
		rng.seed = hash(xy)
		var species := FIR if rng.randf()<.48 else COTTONWOOD
		var scale_y := rng.randf_range(.62,1.31)
		if not district.elko and Vector2(base.x,base.z).distance_to(Vector2(-17,-38)) < 2: scale_y = .17
		var width := rng.randf_range(.75,1.13)
		if not district.elko and Vector2(base.x-3460,base.z+3960).length()<510:
			species = COTTONWOOD
			scale_y *= .84
			width *= .71
		if district.seattle and base.x>-1110 and base.x<340 and base.z>-295 and base.z<2150:
			species = COTTONWOOD
			scale_y *= .77
			width *= .79
		var rotation := Basis(Vector3.UP,rng.randf_range(0,TAU))
		poses[species].append(Transform3D(rotation.scaled_local(Vector3(width,scale_y,width)),base))
		colors[species].append(Color("e9ecff").lerp(Color("ffedb0"),rng.randf()))
		# One compound surface per tile instead of thousands of physics nodes.
		var top := Vector3.UP*HEIGHT*.60*scale_y
		for i in 7:
			var a := base+Vector3.RIGHT.rotated(Vector3.UP,TAU*i/7)*.19
			var b := base+Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+1)/7)*.19
			faces.append_array(PackedVector3Array([a,b,b+top,b+top,a+top,a]))
	for species in [FIR,COTTONWOOD]:
		if poses[species].is_empty():
			continue
		var tag := suffix+"_"+str(species)
		_batch(models[species],poses[species],colors[species],tag,false)
		_batch(distant[species],poses[species],colors[species],tag,true)
	if faces.is_empty(): return
	var body := StaticBody3D.new()
	body.name = "Trunks"+suffix+"Collision"
	var shape := CollisionShape3D.new()
	var hull := ConcavePolygonShape3D.new()
	hull.set_faces(faces)
	hull.backface_collision = true
	shape.shape = hull
	body.add_child(shape)
	tile_parent.add_child(body)
