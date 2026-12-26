extends SceneTree

const Builder = preload("res://live/mesh.gd")
var failed := 0

func check(ok:bool,why:String):
	if not ok:
		failed+=1
		printerr("FAIL ",why)

func hit(faces:PackedVector3Array,x:float,z:float) -> float:
	var y := -INF
	for i in range(0,faces.size(),3):
		var p = Geometry3D.ray_intersects_triangle(Vector3(x,500.,z),Vector3.DOWN,faces[i],faces[i+1],faces[i+2])
		if p!=null: y = maxf(y,p.y)
	return y

func _initialize():
	var roof := [[.45,.475],[.55,.475],[.55,.525],[.45,.525]]
	var lane := [[.1,.5],[.9,.5]]
	var shop := [[.46,.6],[.49,.6],[.49,.65],[.46,.65]]
	var scene := {"roads":[[lane[0],lane[1],5.,"service","",{},0]],
		"heights":[],"cover":[],"buildings":[[roof,5,0,null,-1,2,"canopy"],[shop,5,1,null,-1,2]],
		"fuel":[{"point":[.5,.5],"roof":roof,"lane":lane}]}
	for y in 65:
		for x in 65: scene.heights.append(x*.2+y*.13+cos(x*.7)*.2)
	var builder = Builder.new()
	var tile:Dictionary = builder.build(scene,200.,Vector2.ZERO,64*1048576)
	check(tile.roads.size()==1,"invented road")
	var walls:PackedVector3Array = tile.shapes.walls.get_faces()
	var details:PackedVector3Array = tile.meshes.detail.get_faces()
	var asphalt:PackedVector3Array = tile.shapes.asphalt.get_faces()
	for i in range(88,113):
		var x := i+.15
		check(not is_finite(hit(walls,x,100.)),"wall across the lane")
		check(hit(asphalt,x,100.)>builder.height(Vector2(x,100.)),"service buried")
		for side in [-4.,4.]:
			var d:float = hit(asphalt,x,100.+side)-builder.height(Vector2(x,100.+side))
			check(absf(d-.068)<.001,"sloping forecourt")
	for x in [92.,100.,108.]:
		check(hit(details,x,100.)-builder.height(Vector2(x,100.))>4.5,"missing canopy clearance")
	check(is_finite(hit(walls,95.,125.)),"nearby shop removed")
	scene.streams=[[[.5,.3],[.5,.7],3.]]
	var wet:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,64*1048576)
	check(not is_finite(hit(wet.shapes.asphalt.get_faces(),100.,104.)),"new pad crosses stream")
	check(is_finite(hit(wet.meshes.detail.get_faces(),100.,100.)),"lost mapped roof over obstructed pad")
	scene.streams=[]
	lane[0][1]=.43
	lane[1][1]=.43
	scene.buildings[1][0]=[[.53,.44],[.545,.44],[.545,.46],[.53,.46]]
	var narrow:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,64*1048576)
	check(is_finite(hit(narrow.shapes.asphalt.get_faces(),100.,91.)),"missing narrow driveway beside shop")
	scene.buildings[1][0]=[[.49,.45],[.51,.45],[.51,.46],[.49,.46]]
	var blocked:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,64*1048576)
	check(not is_finite(hit(blocked.shapes.asphalt.get_faces(),100.,93.)),"driveway crosses shop")
	print("Fuel access failures ",failed)
	quit(int(failed>0))
