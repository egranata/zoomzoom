extends Node3D

# One draw per car, including the rotating wheels, brake lights and indicators.
const PALETTE := ["e4e6ea","243344","a83931","848e95","29577b","fbf6e9","2e554b","4c4747","c8b6a3","8b989f"]
const TRIM := Color("23292e")
const GLASS := Color("233849")
const ALLOY := Color("b7bec5")
const LENS := Color("9f1721")
static var shapes := {}
var body := MeshInstance3D.new()
var spin := 0.
var flash := 0.
var surface:SurfaceTool

func setup(id:int):
	var style := posmod(id,3)
	if not shapes.has(style): shapes[style] = build(style)
	body.mesh = shapes[style]
	add_child(body)
	body.set_instance_shader_parameter("paint",Color(PALETTE[posmod(id*7,PALETTE.size())]))
	flash = posmod(id,11)*.05

func sync(speed:float,braking:bool,signal_direction:int,delta:float):
	spin = fmod(spin-speed*delta/.32,TAU)
	flash = fmod(flash+delta,.72)
	var lit := flash<.36
	body.set_instance_shader_parameter("spin",spin)
	body.set_instance_shader_parameter("lights",Vector3(1. if braking else .04,
		1. if lit and signal_direction in [-1,2] else 0.,1. if lit and signal_direction in [1,2] else 0.))

func vertex(p:Vector3,color:Color,part:int,axle:=0.):
	surface.set_color(color.srgb_to_linear())
	surface.set_uv(Vector2(part,axle))
	surface.add_vertex(p)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color,part:int):
	for p in [a,b,c,c,d,a]: vertex(p,color,part)

# Loft rounded shoulders across longitudinal stations.
func shell(rows:Array,color:Color,part:int):
	var last := []
	for row in rows:
		var z:float = row[0]
		var w:float = row[1]
		var b:float = row[2]
		var t:float = row[3]
		var ring := [Vector3(-w+.07,b,z),Vector3(w-.07,b,z),Vector3(w,b+.06,z),
			Vector3(w,t-.06,z),Vector3(w-.09,t,z),Vector3(-w+.09,t,z),Vector3(-w,t-.06,z),Vector3(-w,b+.06,z)]
		if last:
			for i in 8: quad(last[i-1],ring[i-1],ring[i],last[i],color,part)
		if not last or row==rows.back():
			for i in range(1,7):
				var face := [ring[0],ring[i],ring[i+1]]
				if last: face.reverse()
				for p in face: vertex(p,color,part)
		last = ring

func primitive(mesh:PrimitiveMesh,at:Vector3,rot:Basis,color:Color,part:int,axle:=0.):
	var data := mesh.get_mesh_arrays()
	var points:PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	for index in data[Mesh.ARRAY_INDEX]: vertex(at+rot*points[index],color,part,axle)

func block(at:Vector3,size:Vector3,color:Color,part:=0,rot:=Basis.IDENTITY,axle:=0.):
	var box := BoxMesh.new()
	box.size = size
	primitive(box,at,rot,color,part,axle)

func wheel(side:float,z:float):
	var center := Vector3(.8*side,-.23,z)
	for ring in [[.32,.23,0.,Color("16181a")],[.218,.02,.12,TRIM],[.082,.027,.137,ALLOY]]:
		var disk := CylinderMesh.new()
		disk.radial_segments = 16
		disk.rings = 0
		disk.height = ring[1]
		disk.top_radius = ring[0]
		disk.bottom_radius = ring[0]
		primitive(disk,center+Vector3.RIGHT*side*ring[2],Basis(Vector3.BACK,PI/2),ring[3],2,z)
	for j in 5:
		var rotation := Basis(Vector3.RIGHT,TAU*j/5)
		block(center+rotation*Vector3(.136*side,.14,0),Vector3(.014,.15,.046),ALLOY,2,rotation,z)

func build(style:int) -> ArrayMesh:
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var high := .89 if style==0 else 1. if style==1 else 1.12
	var rear := [.68,1.26,1.48][style] as float
	var tail := [1.49,1.86,1.98][style] as float
	shell([[-2.16,.77,-.28,.17],[-2.02,.88,-.34,.24],[-1.08,.9,-.36,.33],
		[1.5,.9,-.36,.4],[2.06,.86,-.31,.36],[2.16,.76,-.27,.27]],Color.WHITE,1)
	shell([[-1.18,.82,.28,.43],[-.43,.72,.3,high],[rear,.72,.33,high],[tail,.83,.34,.49]],GLASS,3)
	shell([[-.49,.69,high-.12,high+.02],[-.26,.71,high-.11,high+.06],[rear,.7,high-.1,high+.025]],Color.WHITE,1)
	block(Vector3(0,-.07,-2.155),Vector3(1.27,.21,.055),TRIM)
	block(Vector3(0,-.19,2.13),Vector3(1.51,.09,.08),TRIM)
	block(Vector3(0,.05,2.168),Vector3(.4,.14,.026),Color("e8dfca"))
	block(Vector3(0,.35,tail),Vector3(.35,.043,.04),LENS,4)
	for side in [-1.,1.]:
		wheel(side,-1.33)
		wheel(side,1.33)
		block(Vector3(.92*side,.44,-.76),Vector3(.19,.12,.17),TRIM)
		block(Vector3(.737*side,(high+.35)/2,.14),Vector3(.07,high-.35,.101),TRIM)
		block(Vector3(.57*side,.13,-2.14),Vector3(.39,.1,.065),Color("fff4ce"),7)
		block(Vector3(.56*side,.18,2.14),Vector3(.41,.115,.065),LENS,4)
		for end in [-1.,1.]:
			block(Vector3(.76*side,.15,end*2.11),Vector3(.12,.11,.12),Color("994311"),5 if side<0 else 6)
			block(Vector3(.9*side,.22,.36+end*.53),Vector3(.025,.035,.158),ALLOY)
		if style==2:
			block(Vector3(.56*side,high+.065,.62),Vector3(.045,.06,1.53),TRIM)
	var material := ShaderMaterial.new()
	material.shader = preload("res://traffic/model.gdshader")
	surface.set_material(material)
	surface.generate_normals()
	surface.index()
	var mesh := surface.commit()
	surface = null
	return mesh
