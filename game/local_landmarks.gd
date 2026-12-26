extends Node3D

# Coordinates in metres. The artisan details are batched into a few material
# groups. Dedicated collision proxies keep glass and balcony trim out of Jolt.
const STEEL := Color("272c31")
const GOLD := Color("eab844")
const BRICK := Color("9b533a")
const EARTH := Color("90735b")
const BASE := Color("b3a594")
const RED := Color("bd1d27")
const WINDOW := Color("426382")
const WHITE := Color("f3ece0")
const OAK := Color("a66b40")
const X_CENTER := Vector2(3613.401,-4271.828)
const FRONT := Vector2(2810.152,-4618.827)
const WIDTH := 56.376
var batches := {}
var collider := StaticBody3D.new()
var rng := RandomNumberGenerator.new()
var frame := Transform3D.IDENTITY

func build(district: Node3D, landmark: String) -> void:
	rng.seed = 172098820
	add_child(collider)
	if landmark == "crossings":
		position = Vector3(X_CENTER.x,district.elevation(X_CENTER.x,X_CENTER.y),X_CENTER.y)
		rotation.y = atan2(4.036,4.837)
		collider.name = "CrossingsCollision"
		_crossings()
		_evergreen(district)
	elif landmark == "coffee":
		position = Vector3(FRONT.x,district.elevation(FRONT.x,FRONT.y),FRONT.y)
		rotation.y = -atan2(.189,WIDTH)
		collider.name = "BuildingsTooleCrossingCollision"
		_toole()
	else:
		push_error("Unknown landmark "+landmark)
	_flush()

func _flush(distance := 680., parent: Node3D = self) -> void:
	for kind in batches:
		var batch: Array = batches[kind]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		if kind=="Metal":
			var tube := CylinderMesh.new()
			tube.radial_segments = 12
			tube.rings = 0
			tube.height = 1
			tube.bottom_radius = 1
			tube.top_radius = 1
			multi.mesh = tube
		else:
			multi.mesh = BoxMesh.new()
		multi.instance_count = batch.size()
		for i in batch.size():
			multi.set_instance_transform(i,batch[i][0])
			multi.set_instance_color(i,batch[i][1])
		var view := MultiMeshInstance3D.new()
		view.name = kind
		view.multimesh = multi
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = .87
		if kind == "Enamel":
			mat.metallic = .2
			mat.roughness = .31
		if kind in ["Glazing","CafeGlass"]:
			mat.roughness = .11
			mat.metallic = .29
		if kind == "CafeGlass":
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1,1,1,.17)
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "Lighting":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if kind in ["Masonry","Glazing"]:
			var finish := ShaderMaterial.new()
			finish.shader = preload("res://local_material.gdshader")
			finish.set_shader_parameter("glass",kind=="Glazing")
			view.material_override = finish
		else:
			view.material_override = mat
		view.visibility_range_end_margin = 35
		view.visibility_range_end = distance
		parent.add_child(view)
	batches.clear()

func _box(x: float,y: float,z: float,w: float,h: float,d: float,color: Color,
		kind := "Masonry", basis := Basis.IDENTITY) -> void:
	if not batches.has(kind):
		batches[kind] = []
	var pose := Transform3D(basis.scaled_local(Vector3(w,h,d)), Vector3(x,y,z))
	batches[kind].append([frame*pose,color])

func _hit(p: Vector3,size: Vector3, basis := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = frame*Transform3D(basis,p)
	collider.add_child(node)

func _text(value: String, p: Vector3, height: float, tint: Color, yaw := 0.0) -> void:
	var label := Label3D.new()
	label.text = value
	label.font_size = 92
	label.pixel_size = height/68
	label.outline_size = 0
	label.modulate = tint
	label.double_sided = false
	label.transform = frame*Transform3D(Basis(Vector3.UP,yaw),p)
	label.visibility_range_end = 135
	add_child(label)

func _crossings() -> void:
	# Four independent pairs of enamel beams, set into a bed of stone.
	_box(0,.01,0,8,.21,3.1,Color("925f4d"))
	_box(0,.112,1.49,7.99,.1,.15,Color("e5b344"))
	_box(0,.13,.46,6.64,.08,1.06,Color("6f6c63"))
	_hit(Vector3(0,.03,0),Vector3(8,.21,3.1))
	for i in 164:
		var s := rng.randf_range(.06,.19)
		_box(rng.randf_range(-3.3,3.3),.18,rng.randf_range(-.02,.98),s,s*.56,s*.74,
			Color("46423e").lerp(Color("c8bfb3"),rng.randf()),"Masonry",Basis(Vector3.UP,rng.randf()*PI))
	for j in 4:
		var x := (j-1.5)*1.52
		for side in [-1.,1.]:
			var tilt := Basis(Vector3.BACK,side*atan2(1.33,3.12))
			_box(x,1.74,.5+side*.034,.269,3.42,.244,Color("db091e"),"Enamel",tilt)
			_hit(Vector3(x,1.74,.5+side*.034),Vector3(.269,3.42,.244),tilt)
	# Low wingwalls and raised fins are independent of the steel frame.
	_box(0,.44,-.79,6.93,.63,.78,BASE)
	_hit(Vector3(0,.44,-.79),Vector3(6.93,.63,.78))
	for side in [-1.,1.]:
		_box(side*.68,1.43,-.77,.2,2.6,1.26,Color("c7c1b6"))
		_box(side*1.68,.77,-.77,1.81,.08,.85,Color("d6d1c8"))
		_hit(Vector3(side*.68,1.43,-.77),Vector3(.2,2.6,1.26))

func _window(x: float,y: float,z: float,w: float,h: float,cols: int) -> void:
	_box(x,y,z,w+.12,h+.12,.14,STEEL)
	var pane := w/cols
	for k in cols:
		var color := WINDOW.lerp(Color("23364a"),rng.randf_range(.01,.45))
		var cx := x-w*.5+(k+.5)*pane
		_box(cx,y,z+.083,pane-.055,h,.033,color,"Glazing")
		if h>1.85:
			_box(cx,y+h*.32,z+.11,pane,.057,.047,STEEL)
	_box(x,y+h*.5+.103,z+.065,w+.27,.126,.37,STEEL)

func _rail(x: float,y: float,z: float,w: float) -> void:
	_box(x,y+1.01,z,w,.069,.071,STEEL)
	_box(x,y+.13,z,w,.048,.043,STEEL)
	var n := maxi(1,int(w/.16))
	for i in n+1:
		var post := .053 if i%7==0 else .022
		_box(x-w*.5+i*w/n,y+.55,z,post,.91,post,STEEL)

func _upper(x: float,w: float,style: String) -> void:
	if style == "balcony":
		_box(x,7.92,-1.73,w,7.02,.22,Color("54483c"))
		for y in [4.38,7.54]:
			_box(x,y,-.55,w,.16,2.12,STEEL)
			_window(x,y+1.33,-1.55,w*.79,2.45,3)
			_rail(x,y+.075,.44,w)
		return
	var corner := style=="corner"
	var brick := style=="cedar"
	var height := 8.23 if corner else (6.77 if brick else 7.35)
	var depth := .19 if brick else .62
	var tint := GOLD if corner else (BRICK if brick else EARTH)
	_box(x,4.25+height*.5,depth-1.21,w,height,2.42,tint)
	if brick:
		for j in 45:
			_box(x,4.33+j*.148,depth+.009,w,.012,.019,Color("6f3b29"))
	else:
		for j in [1,2,3]:
			_box(x+w*(j*.25-.5),4.25+height*.5,depth+.004,.011,height,.016,tint.darkened(.14))
	var span := w*(.46 if brick else .84)
	_window(x,6.03,depth+.02,span,1.36,2 if brick else 3)
	_window(x,9.37,depth+.02,span,1.46 if brick else 2.42,2 if brick else 3)
	_box(x,4.29+height,depth-.87,w+(.95 if corner else .16),.14,3.02,STEEL)

func _upper_street() -> void:
	var cursor := 0.0
	for item in [[4.8,"corner"],[4.7,"cedar"],[3.95,"balcony"],[5.1,"stone"],
			[3.95,"balcony"],[5.1,"stone"],[3.95,"balcony"],[5.1,"stone"],
			[4.7,"cedar"],[3.95,"balcony"]]:
		var w: float = item[0]
		_upper(cursor+w*.5,w,item[1])
		cursor += w
	_box(47.82,7.93,-1.0,7.76,7.36,2.12,EARTH)
	_box(45.83,6.12,.19,3.4,12.53,.44,BASE)
	for y in [6.,9.34]:
		_window(46.58,y,.45,.78,1.7,1)
		_box(46.58,y+1.,.65,1.05,.2,.55,RED)
	_text("8\n1\n2",Vector3(45.18,7.59,.46),.5,WHITE)
	_upper(WIDTH-2.41,4.82,"corner")

func _interior() -> void:
	_box(6.4,.1,-3.4,12.8,.2,7.2,Color("675443"))
	_box(6.4,4.14,-3.4,12.8,.18,7.2,Color("966d42"))
	_box(6.4,2.08,-5.84,12.8,4.16,.2,Color("574331"))
	# Original interior image on a recessed wall behind real tables and lights.
	if ResourceLoader.exists("res://art/interior.jpg"):
		var quad := QuadMesh.new()
		quad.size = Vector2(8.55,4.1)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = load("res://art/interior.jpg")
		quad.material = mat
		var image := MeshInstance3D.new()
		image.mesh = quad
		image.position = Vector3(6.4,2.16,-5.69)
		add_child(image)
	_box(6.3,.67,-4.85,6.7,.96,.68,OAK)
	_box(6.3,1.18,-4.85,6.96,.1,.86,WHITE)
	_cafe_accents()
	# Street glazing, transoms and recessed doors.
	for i in 9:
		var cx := .92+i*1.41
		_box(cx,1.96,.009,1.39,3.54,.024,Color("608599"),"CafeGlass")
		_box(cx-.702,1.99,.032,.093,3.89,.12,STEEL)
		_box(cx,2.85,.055,1.42,.077,.12,STEEL)
		_box(cx,.34,.055,1.42,.18,.12,STEEL)
	for x in [0.,12.9]:
		_box(x,1.95,0,.55,4.7,.67,BASE)
	for x in [6.12,6.91]:
		_box(x,1.31,.165,.054,.66,.11,WHITE)
	_box(6.42,3.875,.51,12.45,1.15,.47,Color("1e3936"))
	_text("H U N T E R   B A Y",Vector3(6.42,4.023,.765),.54,WHITE)
	_text("C O F F E E    R O A S T E R S",Vector3(6.42,3.55,.765),.224,Color("efca93"))
	_box(6.46,3.2,.69,12.78,.145,1.89,RED)
	_box(6.46,3.12,1.585,12.78,.21,.11,Color("a21621"))
	for col in [0.58,2.05,10.89,12.28]:
		_box(col,3.67,.91,.037,.044,1.51,STEEL,"Masonry",Basis(Vector3.RIGHT,.524))
		_box(col,3.04,1.11,.26,.052,.14,Color("ffc275"),"Lighting")
	_box(1.66,2.78,.81,.075,.075,1.52,STEEL)
	_box(1.66,2.12,1.49,.11,1.17,1.32,Color("15392f"))
	_text("HUNTER\nBAY",Vector3(1.727,2.12,1.49),.224,WHITE,PI*.5)
	_text("HUNTER\nBAY",Vector3(1.594,2.12,1.49),.224,WHITE,-PI*.5)
	_text("812   D",Vector3(6.54,2.61,.13),.18,WHITE)

func _toole() -> void:
	# Local X runs along Toole. The west return follows the mapped diagonal.
	var footprint := [Vector2(0,0),Vector2(WIDTH,0),Vector2(WIDTH,-26.92),
		Vector2(10.44,-27.26),Vector2(0,-4.08)]
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for xy in footprint:
		points.append(Vector3(xy.x,-1,xy.y))
		points.append(Vector3(xy.x,12,xy.y))
	hull.points = points
	var node := CollisionShape3D.new()
	node.shape = hull
	collider.add_child(node)
	_box(33.44,5.29,-16.35,45.63,11.75,20.78,Color("735748"))
	_box(34.58,5.29,-3.89,43.56,11.75,4.09,Color("705547"))
	_box(34.67,1.62,-1.14,43.4,5.2,2.3,BASE)
	_box(6.39,7.75,-3.94,12.78,6.8,4.2,EARTH)
	_upper_street()
	for j in 11:
		var x := 15.13+j*3.87
		_window(x,2.12,.032,2.46,2.79,2)
		_box(x,3.24,.29,2.72,.17,.85,RED)
		_box(x+1.89,2.04,.046,.049,4.29,.058,Color("908474"))
	_interior()
	# Return walls, windows, corner parapets and roof along all remaining faces.
	for i in range(1,footprint.size()):
		var a: Vector2 = footprint[i]
		var b: Vector2 = footprint[(i+1)%footprint.size()]
		var dir := a.direction_to(b)
		var span := a.distance_to(b)
		frame = Transform3D(Basis(Vector3.UP,atan2(-dir.y,dir.x)),Vector3(a.x,0,a.y))
		_box(span*.5,5.32,-.19,span,11.77,.36,BRICK if i==1 else EARTH)
		_box(span*.5,1.74,-.1,span,5,.22,BASE)
		_box(span*.5,11.28,-.23,span+.05,.18,.89,STEEL)
		var count := maxi(1,roundi(span/4.56))
		for k in count:
			var x := span*(k+.5)/count
			_window(x,2.1,.013,span/count*.67,2.55,2)
			_window(x,6.03,.013,span/count*.69,1.34,3)
			_window(x,9.37,.013,span/count*.69,2.2,3)
			if i==1:
				_box(x,3.18,.29,3.12,.153,.91,RED)
		if i==1:
			for x in [2.1,span-2.1]:
				_upper(x,4.2,"corner")
	frame = Transform3D.IDENTITY
	# Roof uses the same concave-free footprint as the collision volume.
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	roof.set_normal(Vector3.UP)
	for i in range(2,footprint.size()):
		for j in [0,i,i-1]:
			roof.add_vertex(Vector3(footprint[j].x,11.23,footprint[j].y))
	var mesh := MeshInstance3D.new()
	mesh.mesh = roof.commit()
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = STEEL
	roof_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = roof_mat
	add_child(mesh)
	for x in [8.,23.,38.,47.]:
		_box(x,11.65,-11,2.7,.9,2.3,Color("878887"))
	# Outside café seating, planters and the strip of sidewalk to Toole Ave.
	for i in 24:
		for j in 3:
			_box(1.175+i*2.35,-.13,j*2.81+1.405,2.335,.38,2.79,
				Color("c7c1b7").darkened(rng.randf_range(.0,.063)))
	# Café menu board and real structural framing around the entrance.
	_box(7.61,.73,3.78,.82,1.22,.075,OAK)
	_box(7.61,.73,3.83,.735,1.095,.034,Color("293932"))
	_text("TODAY",Vector3(7.61,1.09,3.86),.10,WHITE)
	_text("espresso\nlatte\ncold brew",Vector3(7.61,.66,3.86),.079,WHITE)
	for dx in [-.354,.354]:
		_box(7.61+dx,.69,3.53,.054,1.36,.055,OAK,"Masonry",Basis(Vector3.RIGHT,.38))
		_box(7.61+dx,.69,3.79,.054,1.36,.055,OAK)
	_hit(Vector3(7.61,.73,3.66),Vector3(.82,1.28,.43))
	for x in [5.61,7.25]:
		_box(x,1.47,.122,.095,2.83,.11,STEEL)
	_box(6.43,2.82,.122,1.72,.12,.11,STEEL)
	_box(6.43,.09,.32,1.98,.18,.69,Color("b7afa2"))
	for x in [2.5,5.2,9.5,12.2]:
		_table(x,2.49,false)
	_plants()

func _evergreen(district: Node3D) -> void:
	var nursery = district.get("forest")
	if nursery == null or nursery.models.is_empty(): return
	var pine := MeshInstance3D.new()
	pine.mesh = nursery.models[0]
	pine.position = transform.affine_inverse()*Vector3(3615,district.elevation(3615,-4280),-4280)
	pine.scale = Vector3(1.33,1.16,1.33)
	pine.visibility_range_end = 680.0
	add_child(pine)
	_hit(pine.position+Vector3.UP*2,Vector3(.47,4,.47))

func _rod(a: Vector3,b: Vector3,r: float,tint: Color) -> void:
	var direction := (a-b).normalized()
	var b0 := direction.cross(Vector3.BACK if absf(direction.z)<.95 else Vector3.UP).normalized()
	var pose := Transform3D(Basis(b0,direction,b0.cross(direction)).scaled_local(
		Vector3(r,a.distance_to(b),r)),(a+b)*.5)
	if not batches.has("Metal"):
		batches["Metal"] = []
	batches["Metal"].append([frame*pose,tint])

func _chair(p: Vector3, angle: float, tint: Color) -> void:
	frame = Transform3D(Basis(Vector3.UP,angle),p)
	for side in [-1.,1.]:
		_rod(Vector3(.228*side,.05,-.231),Vector3(.185*side,.521,-.165),.019,STEEL)
		_rod(Vector3(.224*side,.05,.226),Vector3(.185*side,.521,.167),.019,STEEL)
		_rod(Vector3(.185*side,.521,-.165),Vector3(.2*side,.964,-.254),.019,STEEL)
		_rod(Vector3(.185*side,.487,-.165),Vector3(.185*side,.487,.167),.021,STEEL)
	for z in [-.17,.17]:
		_rod(Vector3(-.185,.49,z),Vector3(.185,.49,z),.012,STEEL)
	for i in 5:
		_box(0,.508,(i-2)*.087,.444,.031,.074,tint)
	for i in 3:
		_box(0,.76+i*.09,-.196-i*.018,.45,.074,.028,tint,"Masonry",Basis(Vector3.RIGHT,-.2))
	frame = Transform3D.IDENTITY

func _table(x: float,z: float,inside: bool) -> void:
	var shade := Color("b27547") if inside else Color("ae7252")
	_rod(Vector3(x,.05,z),Vector3(x,.85,z),.054,STEEL)
	_rod(Vector3(x,.065,z),Vector3(x,.105,z),.247,STEEL)
	for i in 7:
		_box(x,.854,z+(i-3)*.11,.87,.052,.106,shade.lightened(rng.randf_range(0,.14)))
	for side in [-1.,1.]:
		_chair(Vector3(x+side*.675,0,z+rng.randf_range(-.094,.094)),
			-side*PI*.5+rng.randf_range(-.22,.22),shade.darkened(.18))
	if inside: return
	_hit(Vector3(x,.47,z),Vector3(1.62,.84,.77))
	_rod(Vector3(x-.24,.893,z-.2),Vector3(x-.24,1.00,z-.2),.054,WHITE)
	_rod(Vector3(x-.24,1.0,z-.2),Vector3(x-.24,1.002,z-.2),.048,Color("462717"))

func _plants() -> void:
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in [1.1,13.4,22.,34.,48.]:
		_box(x,.39,3.49,1.37,.66,.76,Color("644536"))
		_box(x,.72,3.49,1.43,.076,.824,Color("885949"))
		_box(x,.77,3.49,1.34,.05,.73,Color("2c241f"))
		_hit(Vector3(x,.39,3.49),Vector3(1.37,.72,.76))
		for tuft in 5:
			var origin := Vector3(x+(tuft-2)*.25,.79,3.49+rng.randf_range(-.18,.18))
			for i in 75:
				var a := rng.randf()*TAU
				var rad := Vector3(cos(a),0,sin(a))
				var radius := rng.randf_range(.09,.48)
				var width := rad.cross(Vector3.UP)*rng.randf_range(.012,.043)
				var height := rng.randf_range(.34,.57)*(1.3-radius)
				var start := origin+rad*.045
				var mid := start+rad*radius*.46+Vector3.UP*height*.78
				var tip := start+rad*radius+Vector3.UP*(height-radius*.41)
				var tone := Color("254920").lerp(Color("a9bb4d"),rng.randf())
				leaves.set_normal((Vector3.UP+rad).normalized())
				leaves.set_color(tone.darkened(.28))
				for v in [start-width,start+width,mid-width,mid-width,start+width,mid+width]:
					leaves.add_vertex(v)
				leaves.set_color(tone)
				for v in [mid-width,mid+width,tip]: leaves.add_vertex(v)
	var foliage := MeshInstance3D.new()
	foliage.mesh = leaves.commit()
	var mat := StandardMaterial3D.new()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	foliage.material_override = mat
	foliage.visibility_range_end = 190
	add_child(foliage)

func _cafe_accents() -> void:
	# Timber cladding transitions to the illuminated scene behind the counter.
	for side in [-1.,1.]:
		for i in 13:
			var x: float = 6.41+side*(4.18+i*.18)
			_box(x,2.16,-5.55,.168,4.1,.084,OAK.darkened(rng.randf_range(.09,.28)))
		var panel_x: float = 6.41+side*5.23
		_box(panel_x,2.52,-5.46,1.69,1.95,.09,Color("1a2b29"))
		_text("COFFEE\n\nEspresso\nLatte\nCappuccino\nCold Brew",
			Vector3(panel_x,2.56,-5.39),.147,WHITE)
		for j in 8:
			_box(6.41+side*6.21,2.25,-.33-j*.705,.096,4.2,.693,Color("cab089"))
	for i in 12:
		_box(6.4,4.064,-.21-i*.494,12.7,.047,.482,OAK.darkened(rng.randf_range(.08,.32)))
	for x in [2.1,4.95,7.76,10.63]:
		_table(x,-1.81,true)
		_rod(Vector3(x,2.54,-1.81),Vector3(x,4.09,-1.81),.014,STEEL)
		_rod(Vector3(x,2.5,-1.81),Vector3(x,2.67,-1.81),.174,Color("313336"))
		_box(x,2.475,-1.81,.273,.044,.275,Color("ffc376"),"Lighting")
