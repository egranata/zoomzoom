extends Node3D

var model := 0
var wheels: Array[Node3D] = []
var indicators: Array[StandardMaterial3D] = []
var lit := false
var fronts:StandardMaterial3D
var lamps: StandardMaterial3D
var spin := 0.0

func finish(hex: String, metal := 0.0, rough := 0.45) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.metallic = metal
	mat.roughness = rough
	return mat

func part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	node.position = pos
	return node

func block(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = size
	return part(parent, cube, mat, pos)

func disk(parent: Node3D, radius: float, depth: float, offset: float, mat: Material) -> void:
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 32
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = depth
	part(parent, cyl, mat, Vector3(offset,0,0)).rotation.z = PI/2

# Loft eight-sided cross sections. Each row gives z, half-width, floor and roof.
func shell(rows: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last: Array[Vector3] = []
	for row in rows:
		var z: float = row[0]
		var w: float = row[1]
		var b: float = row[2]
		var t: float = row[3]
		var ring: Array[Vector3] = [Vector3(-w+.07,b,z),Vector3(w-.07,b,z),Vector3(w,b+.07,z),Vector3(w,t-.08,z),Vector3(w-.10,t,z),Vector3(-w+.10,t,z),Vector3(-w,t-.08,z),Vector3(-w,b+.07,z)]
		if not last.is_empty():
			for i in 8:
				var j := (i+1)%8
				for p in [last[i],ring[i],ring[j],last[i],ring[j],last[j]]:
					st.add_vertex(p)
		if row == rows.front() or row == rows.back():
			for i in range(1,7):
				var face := [ring[0],ring[i],ring[i+1]]
				if row == rows.back():
					face.reverse()
				for p in face:
					st.add_vertex(p)
		last = ring
	st.generate_normals()
	part(self, st.commit(), mat, Vector3.ZERO)

func _ready() -> void:
	var paint := finish(preload("res://vehicles.gd").MODELS[model].color,.42,.23)
	var glass := finish("1b3042",.29,.16)
	var rubber := finish("13171c")
	var trim := finish("29313b",.4)
	var alloy := finish("d1d8df",.72,.26)
	var white := finish("f6f4de")
	fronts = finish("fff1c9")
	fronts.emission_enabled = true
	fronts.emission = Color("fff1c9")
	fronts.emission_energy_multiplier = 0.
	lamps = finish("dc152c")
	lamps.emission_enabled = true
	lamps.emission = Color("ff0a14")
	shell([[-2.16,.73,-.30,.14],[-2.01,.87,-.36,.23],[-1.3,.90,-.36,.31],[-.87,.89,-.36,.36],[1.42,.90,-.36,.41],[2.05,.86,-.31,.36],[2.16,.74,-.26,.29]],paint)
	if model==2:
		shell([[-1.37,.81,.29,.41],[-.33,.70,.33,.70],[.38,.71,.34,.71],[1.72,.83,.35,.43]],glass)
		shell([[-.48,.68,.59,.69],[.15,.70,.61,.76],[.62,.67,.56,.68]],paint)
		block(self,Vector3(1.56,.08,.25),Vector3(0,-.38,2),rubber)
		for x in range(-3,4):
			block(self,Vector3(.035,.14,.32),Vector3(x*.20,-.37,2.02),trim)
	elif model==1:
		shell([[-1.18,.83,.29,.42],[-.52,.73,.31,.91],[.59,.74,.34,.93],[1.31,.81,.35,.44]],glass)
		shell([[-.59,.72,.78,.93],[.59,.73,.78,.97],[.76,.71,.73,.87]],paint)
		block(self,Vector3(.58,.12,.44),Vector3(0,.37,-1.54),trim)
		block(self,Vector3(1.72,.07,.31),Vector3(0,.70,1.88),trim)
		for side in [-1,1]:
			block(self,Vector3(.07,.35,.19),Vector3(.61*side,.53,1.88),paint)
			block(self,Vector3(.29,.29,.04),Vector3(.77*side,-.30,1.69),rubber)
	else:
		shell([[-1.09,.83,.29,.46],[-.42,.71,.32,.865],[.65,.72,.34,.88],[1.46,.83,.34,.52],[1.57,.83,.34,.49]],glass)
		shell([[-.49,.69,.75,.91],[.57,.72,.76,.94],[.84,.70,.74,.89]],paint)
	block(self,Vector3(1.52,.1,.16),Vector3(0,.38,1.98),paint)
	block(self,Vector3(1.45,.12,.09),Vector3(0,-.205,2.13),trim)
	block(self,Vector3(1.25,.22,.09),Vector3(0,-.075,-2.15),rubber)
	block(self,Vector3(.37,.135,.03),Vector3(0,.046,2.18),white)
	block(self,Vector3(1.22,.04,.065),Vector3(0,.21,2.145),trim)
	block(self,Vector3(.43,.16,.024),Vector3(0,.046,2.163),rubber)
	block(self,Vector3(.29,.031,.026),Vector3(0,.486,1.57),lamps)
	block(self,Vector3(.10,.045,.025),Vector3(0,.218,2.178),alloy)
	for i in 6:
		block(self,Vector3(.016,.063,.008),Vector3(-.113+i*.045,.046,2.198),trim)
	for sign_x in [-1.0,1.0]:
		var s: float = sign_x
		var amber := finish("b75908")
		amber.emission_enabled = true
		amber.emission = Color("ff9000")
		amber.emission_energy_multiplier = 0
		indicators.append(amber)
		block(self,Vector3(.19,.125,.155),Vector3(.705*s,.19,2.117),amber)
		block(self,Vector3(.155,.104,.125),Vector3(.706*s,.115,-2.126),amber)
		block(self,Vector3(.045,.048,.14),Vector3(1.013*s,.47,-.72),amber)
		if model!=0:
			var pipe := CylinderMesh.new()
			pipe.top_radius = .062
			pipe.bottom_radius = .062
			pipe.height = .24
			part(self,pipe,alloy,Vector3(s*.57,-.267,2.09)).rotation.x = PI/2
			block(self,Vector3(.065,.09,2.09),Vector3(.894*s,-.36,0),trim)
		block(self,Vector3(.08,.34 if model==2 else .51,.085),Vector3(.76*s,.51 if model==2 else .59,.2),trim).rotation.z = .24*s
		block(self,Vector3(.085,.13,.95),Vector3(.726*s,.55 if model==2 else .646,1.03),paint).rotation.x = .23 if model==2 else .48
		block(self,Vector3(.19,.11,.18),Vector3(.923*s,.47,-.72),paint)
		block(self,Vector3(.41,.115,.105),Vector3(.574*s,.19,2.12),lamps)
		block(self,Vector3(.12,.055,.05),Vector3(.45*s,.17,2.16),white)
		block(self,Vector3(.39,.10,.11),Vector3(.55*s,.115,-2.13),fronts)
		block(self,Vector3(.06,.10,1.85),Vector3(.876*s,-.327,0),trim)
		for z in [-.2,.75]:
			block(self,Vector3(.035,.035,.155),Vector3(.90*s,.235,z),alloy)
	for i in 4:
		var s := -1.0 if i%2==0 else 1.0
		var wheel := Node3D.new()
		add_child(wheel)
		wheels.append(wheel)
		wheel.position = Vector3(.80*s,-.23,-1.33 if i<2 else 1.33)
		disk(wheel,.32,.24,0,rubber)
		disk(wheel,.229,.02,.121*s,trim)
		disk(wheel,.068,.045,.13*s,alloy)
		for j in 5:
			var angle := TAU*j/5
			block(wheel,Vector3(.025,.18,.042),Vector3(.138*s,.133*cos(angle),.133*sin(angle)),alloy).rotation.x = angle

func sync(car, delta: float, braking: bool) -> void:
	spin = fmod(spin - car.speed_mps*delta/.32,TAU)
	for i in 4:
		wheels[i].rotation = Vector3(spin,car.steer if i<2 else 0.0,0)
		if car.wheel_data.size()==4:
			wheels[i].position.y = car.wheel_data[i].y
	lamps.emission_energy_multiplier = 3.5 if braking else (1. if lit else .08)
	fronts.emission_energy_multiplier = 4. if lit else 0.

func signal_lights(direction: int) -> void:
	for i in 2:
		var on := direction == (i*2-1)
		indicators[i].emission_energy_multiplier = 3.5 if on else 0.0
		indicators[i].albedo_color = Color("ffb000") if on else Color("8c4006")
