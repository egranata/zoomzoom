extends Node3D

# Metre-scale jointed figure. Share a small wardrobe of meshes across the
# district, animating only the joints of the walkers currently in view.
const COATS := ["c8633a","24475a","9a334d","9a8445","38796c","3f566f","73538b","57783c"]
const SKIN := ["9c6449","e0ae85","f6c3a2","714837"]
const HAIR := ["392c28","684b36","c5965a","302923"]
const TROUSERS := ["283d55","4a4c52","303137","705d4b"]
const WALK := ["    ##   ","    ##   ","    #    ","  ###    "," #  ##   "," #  # #  ","   ##  # ","  #  #   ","  #   #  "," #    #  ","##    ## "]
const WAIT := ["    #    ","  # # #  ","  # # # #","  # # # #","  # # # #","# #######","#########"," ####### ","  ###### ","   ####  ","   ####  "]
var torso:MeshInstance3D
var arms:Array[MeshInstance3D] = []
var thighs:Array[MeshInstance3D] = []
var shins:Array[MeshInstance3D] = []
var stride := 0.
var amplitude := 0.

static func ring(st:SurfaceTool,center:Vector3,width:float,depth:float,h:float,tint:Color):
	# A bevel at each end of an elliptical section rounds the silhouette.
	var previous := PackedVector3Array()
	for level in [Vector2(-.50,.02),Vector2(-.43,.85),Vector2(-.27,1.),Vector2(.28,1.),Vector2(.43,.85),Vector2(.5,.02)]:
		var row := PackedVector3Array()
		for i in 10:
			var t := i*TAU/10.
			row.append(center+Vector3(cos(t)*width*.5*level.y,h*level.x,sin(t)*depth*.5*level.y))
		if previous:
			st.set_color(tint.srgb_to_linear())
			for j in 10:
				for p in [previous[j-1],previous[j],row[j],row[j],row[j-1],previous[j-1]]:
					st.add_vertex(p)
		previous = row

static func garment(specs:Array) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for spec in specs: ring(surface,spec[0],spec[1],spec[2],spec[3],spec[4])
	surface.generate_normals()
	surface.index()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = .87
	surface.set_material(material)
	return surface.commit()

static func outfit(i:int) -> Array:
	var coat := Color(COATS[i])
	var skin := Color(SKIN[(i*3+floori(i*.25))%4])
	var hair := Color(HAIR[(i+1)%4])
	var denim := Color(TROUSERS[i%4])
	var top := [
		[Vector3(0,.891,0),.344,.25,.22,denim],
		[Vector3(0,1.187,0),.399,.287,.607,coat],
		[Vector3(0,1.397,0),.449,.277,.194,coat],
		[Vector3(0,1.11,-.134),.024,.018,.305,coat.darkened(.26)],
		[Vector3(0,1.472,0),.131,.125,.216,skin],
		[Vector3(0,1.611,-.018),.188,.209,.241,skin],
		[Vector3(0,1.684,.009),.209,.224,.128,hair],
		[Vector3(0,1.627,.067),.192,.113,.146,hair],
		[Vector3(0,1.596,-.119),.034,.036,.047,skin],
		[Vector3(0,1.558,-.112),.059,.009,.009,skin.darkened(.36)]]
	for side in [-1.,1.]:
		top.append([Vector3(side*.094,1.598,-.01),.027,.044,.058,skin])
		top.append([Vector3(side*.037,1.625,-.115),.018,.01,.011,Color("241e1b")])
		top.append([Vector3(side*.036,1.641,-.114),.044,.012,.009,hair])
	if i%3==0:
		top.append([Vector3(0,1.698,-.012),.216,.241,.131,coat.darkened(.2)])
		top.append([Vector3(0,1.673,-.097),.215,.222,.03,coat.darkened(.33)])
	if i%2==1:
		top.append([Vector3(0,1.267,.177),.343,.166,.43,Color("433c3d")])
		top.append([Vector3(0,1.198,.257),.238,.073,.192,Color("6e5a4a")])
		for side in [-1.,1.]:
			top.append([Vector3(side*.127,1.357,-.088),.048,.061,.287,Color("443d3e")])
	return [
		garment(top),
		garment([[Vector3(0,-.208,.0),.127,.143,.461,coat],
			[Vector3(0,-.461,-.043),.104,.113,.291,coat.darkened(.1)],
			[Vector3(0,-.602,-.071),.088,.1,.157,skin]]),
		garment([[Vector3(0,-.187,0),.161,.191,.482,denim]]),
		garment([[Vector3(0,-.171,0),.143,.151,.453,denim],
			[Vector3(0,-.390,-.054),.138,.268,.123,Color("303136")],
			[Vector3(0,-.43,-.054),.139,.267,.037,Color("cec9bb")]])]

static func part(parent:Node3D,shape:Mesh,offset:Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.position = offset
	parent.add_child(node)
	return node

func dress(cache:Dictionary,style:int):
	var i := style%COATS.size()
	if not cache.has(i): cache[i] = outfit(i)
	var clothes:Array = cache[i]
	torso = part(self,clothes[0],Vector3.ZERO)
	for side in [-1.,1.]:
		arms.append(part(torso,clothes[1],Vector3(.229*side,1.411,0)))
		var leg := part(torso,clothes[2],Vector3(.088*side,.856,0))
		thighs.append(leg)
		shins.append(part(leg,clothes[3],Vector3(0,-.411,0)))
	scale = Vector3.ONE*(.965+.019*(style%7))
	stride = fmod(style*.79,TAU)

func animate(delta:float,speed:float):
	amplitude = move_toward(amplitude,minf(1.45,speed/1.42),delta*6.)
	stride = fmod(stride+minf(10.5,speed*TAU/1.48)*delta,TAU)
	var swing := sin(stride)
	var lowest := INF
	torso.rotation.z = amplitude*.025*swing
	for i in 2:
		var beat := swing if i==0 else -swing
		var lift := maxf(0.,cos(stride)*(1. if i==0 else -1.))
		thighs[i].rotation.x = amplitude*(.401*beat+.255*lift)
		shins[i].rotation.x = -amplitude*(.596*lift+.046)
		arms[i].rotation.x = -.314*amplitude*beat+.053
		# Keep the supporting shoe grounded as the knee flexes.
		var leg := thighs[i].transform*shins[i].transform
		for z in [-.167,.059]:
			lowest = minf(lowest,(torso.basis*(leg*Vector3(0,-.447,z))).y)
	torso.position.y = -lowest

# Low-resolution LED pictograms distinguish walk and wait by shape as well
# as colour. One shared mesh per state, readable from the far curb.
static func sign(walk:bool) -> ArrayMesh:
	var mask := WALK if walk else WAIT
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in mask.size():
		for x in mask[y].length():
			if mask[y][x]!="#": continue
			var p := Vector3((x-4)*.037,(5-y)*.037,.078)
			for corner in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(1,1),Vector2(1,-1),Vector2(-1,-1)]:
				st.add_vertex(p+Vector3(corner.x,corner.y,0)*.018)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("f0fff9") if walk else Color("ff6535")
	st.set_material(material)
	return st.commit()
