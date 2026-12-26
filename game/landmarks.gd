extends RefCounted

# Local architectural accents on mapped footprints. Dimensions and colors
# are approximations. All faces are baked into the owning tile's detail mesh.
const STONE := Color("eddabc")
const COPPER := Color("416c66")
const RED := Color("99282b")
const DARK := Color("2b353b")
const UP := Vector3.UP
const STYLES := {
	"112540284":["Wilma Theatre",31.4,"945438","633328"],
	"112540283":["First Interstate Bank",24.38,"bd977e","254e5d"],
	"767445681":["The Florence Building",26.5,"c3a07b","292b30"],
	"124767159":["Missoula County Courthouse",15.0,"d4bb96","695647"],
	"671009338":["Northern Pacific Railroad Depot",10.5,"944d3d","344e44"],
}
var district
var mesh: SurfaceTool

func _init(owner, target: SurfaceTool):
	district = owner
	mesh = target

func ring(center: Vector3, radius: float, upper: float, height: float, tint: Color, sides := 16):
	for i in sides:
		var a := Vector3.RIGHT.rotated(UP,TAU*i/sides)
		var b := Vector3.RIGHT.rotated(UP,TAU*(i+1)/sides)
		district.quad(mesh,center+a*radius,center+b*radius,center+b*upper+UP*height,center+a*upper+UP*height,tint)

func box(p: Vector3, along: Vector3, depth: Vector3, height: float, tint: Color):
	var a := p-along-depth
	var b := p+along-depth
	var c := p+along+depth
	var d := p-along+depth
	district.quad(mesh,a,b,c,d,tint)
	for edge in [[a,b],[b,c],[c,d],[d,a]]:
		district.panel(edge[0],edge[1],height,tint)
	district.quad(mesh,d-UP*height,c-UP*height,b-UP*height,a-UP*height,tint)

func pavilion(top: PackedVector3Array, center: Vector3):
	center.y = district.elevation(center.x,center.z)
	var axis := Vector3(.8,0,.6)
	for i in top.size():
		var a := top[i-1]
		var b := top[i]
		a.y = center.y+4
		b.y = a.y
		var ridge := center+UP*9
		var peak := ridge+axis*clampf((a-center).dot(axis),-7,7)
		district.tri(mesh,a,b,peak,Color("fff8da"))
		district.tri(mesh,b,peak,ridge,STONE)
		if i%5==0: ring(a-UP*5,.13,.13,5,DARK,6)
	for sign_value in [-1.,1.]:
		var base: Vector3 = center+axis*7*sign_value+UP*8
		ring(base,4,.03,5,Color("fcf5df"))

func decorate(id: String, top: PackedVector3Array, center: Vector3, height: float):
	var right := Vector3(.924,0,.382)
	var front := right.cross(UP)
	var middle := Vector3.ZERO
	for p in top: middle += p
	middle /= top.size()
	for i in top.size():
		var a := top[i-1]
		var b := top[i]
		var side := (b-a).normalized()
		var n := side.cross(UP)
		if n.dot((a+b)*.5-middle)<0: n = -n
		for drop in [.15,1.05,height-4.]:
			var ledge: Vector3 = (a+b)*.5-UP*drop
			box(ledge,(b-a)*.51,n*.32,.32,STONE)
		if id=="767445681" or id=="112540284":
			var count := maxi(1,roundi(a.distance_to(b)/4.5))
			for j in count:
				box(a.lerp(b,float(j)/count)-UP*1.2,side*.16,n*.16,height-1.2,STONE.darkened(.22))
	if id=="124767159":
		var foot := center-UP*.5
		box(foot+UP*7,right*4.8,front*4.8,7,STONE)
		box(foot+UP*7.5,right*5.2,front*5.2,.55,DARK)
		for i in 4:
			var n := right.rotated(UP,PI*.5*i)
			var u := n.cross(UP)
			var clock := foot+UP*3.65+n*4.86
			for k in 32:
				var a := u.rotated(n,TAU*k/32.)
				var b := u.rotated(n,TAU*(k+1)/32.)
				district.tri(mesh,clock,clock+a*2.3,clock+b*2.3,DARK)
				district.tri(mesh,clock+n*.04,clock+a*2+n*.04,clock+b*2+n*.04,Color.WHITE)
			for hand in [u*.85+UP*.73,UP*1.57-u*.45]:
				district.tri(mesh,clock+n*.1-u*.14,clock+n*.1+u*.14,clock+n*.1+hand,DARK)
		ring(foot+UP*7.5,5.1,4,3,COPPER)
		ring(foot+UP*10.5,4,1.1,2.6,COPPER)
		ring(foot+UP*13,1.1,.02,3,STONE)
	elif id=="671009338":
		ring(center,5,4,6,RED,8)
		ring(center+UP*6,5,0,7,COPPER,8)
	elif id=="112540284" or id=="767445681":
		# Both main entrances face east onto Higgins.
		var wilma := id=="112540284"
		var edge := center
		var best := -INF
		for i in top.size():
			var mid := (top[i]+top[i-1])*.5
			if mid.dot(right)>best and top[i].distance_to(top[i-1])>7:
				edge = mid
				best = mid.dot(right)
		var door := edge-UP*height
		var awning := door+UP*5.3+right*1.8
		box(awning,front*5,right*2.15,1.45,RED if wilma else DARK)
		box(awning-UP*.22,front*5.05,right*2.19,.95,Color("ffedbf"))
		district.lettering("THE WILMA" if wilma else "FLORENCE",awning-UP*.69+right*2.23,right,8,.83,DARK)
		if wilma:
			var blade := door+UP*18+right*1.8
			box(blade,front*.35,right*1.65,12.75,RED)
			for direction in [-1.,1.]:
				for j in 5:
					district.lettering("WILMA"[j],blade+front*direction*.4-UP*(1.4+j*2.43),front*direction,2.85,2.3,Color("ffe4a8"))

# The Armory's long axis runs north-south. Fit the barrel vault between
# the two lower concrete wings, retaining the mapped walls for collision.
func armory(y: float):
	var origin := Vector3(-46.4,y,-509.94)
	var concrete := Color("d7d2c0")
	var steel := Color("385765")
	for i in 20:
		var a := PI*i/20.
		var b := PI*(i+1)/20.
		var left := origin+Vector3(14*cos(a),4.8*sin(a),0)
		var right := origin+Vector3(14*cos(b),4.8*sin(b),0)
		var axis := Vector3.BACK*30.5
		district.quad(mesh,left-axis,right-axis,right+axis,left+axis,Color("838f91"))
		box(left+UP*.08,axis,Vector3.RIGHT*.055,.12,steel)
		for side in [-1,1]:
			district.tri(mesh,left+axis*side,right+axis*side,origin+axis*side,concrete)
	for side in [-1,1]:
		var facade: Vector3 = origin+Vector3.BACK*30.92*side
		box(facade,Vector3.RIGHT*22.9,Vector3.BACK*.47,.56,concrete)
		for j in range(-4,5):
			var bay: Vector3 = facade+Vector3.RIGHT*4.45*j
			box(bay-UP*1.15,Vector3.RIGHT*1.85,Vector3.BACK*.17,6.9,steel)
			for k in range(-2,3):
				box(bay+Vector3.RIGHT*k*.79-UP*1.1,Vector3.RIGHT*.05,Vector3.BACK*.25,7.,concrete)
			for k in 4:
				box(bay-UP*(1.1+2.31*k),Vector3.RIGHT*1.92,Vector3.BACK*.23,.09,concrete)
		var normal: Vector3 = Vector3.BACK*side
		box(facade+normal*1.5-UP*6.8,Vector3.RIGHT*7,normal*1.9,.41,Color("263940"))
		district.lettering("MOHAI",facade+normal*.5+UP*1.75,normal,13.,2.8,Color("bc382b"))

func boathouse(y: float):
	var ridge := Vector3(7.47,y+2.9,-466.55)
	var axis := Vector3.BACK*8.35
	for sign_value in [-1,1]:
		var eave := ridge+Vector3(5.6*sign_value,-3.2,0)
		district.quad(mesh,ridge-axis,ridge+axis,eave+axis,eave-axis,Color("454e50"))
		for side in [-1,1]:
			district.tri(mesh,ridge+axis*side,eave+axis*side,ridge+axis*side-UP*3.2,Color("924632"))
		for i in 9:
			box(eave+Vector3.BACK*(2*i-8),Vector3.RIGHT*.09,Vector3.BACK*.09,6.8,STONE)
		box(eave,axis,Vector3.RIGHT*.13,.25,STONE)
