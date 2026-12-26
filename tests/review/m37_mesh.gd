extends SceneTree

const Builder = preload("res://live/mesh.gd")
var failures := 0

func check(ok:bool,msg:String):
	if not ok:
		printerr("FAIL ",msg)
		failures += 1

func _initialize():
	var scene := {"heights":[],"buildings":[[[[.1,.1],[.2,.1],[.2,.2],[.1,.2]],20,123,null,-1]],
		"roads":[[[0,.5],[1,.5],9,"primary","",{},0]],"cover":[]}
	for i in 4225: scene.heights.append(0)
	var result:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,268435456)
	for key in ["ground","asphalt","paint"]:
		var arr = result.meshes[key].surface_get_arrays(0)
		var normals:PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var up := true
		for n in normals:
			if n.y<.999: up = false
		check(up,key+" wrong winding")
	var windows = result.meshes.detail.surface_get_arrays(0)
	var outside := true
	for i in windows[Mesh.ARRAY_VERTEX].size():
		var p:Vector3 = windows[Mesh.ARRAY_VERTEX][i]
		var n:Vector3 = windows[Mesh.ARRAY_NORMAL][i]
		if maxf(absf(p.x-30.),absf(p.z-30.))<=10 or n.dot(p-Vector3(30,0,30))<0:
			outside = false
	check(outside,"glass inside facade")
	scene.buildings.clear()
	var small:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,1)
	check(small.has("error"),"budget bypass without buildings")
	var original:PackedVector3Array = result.meshes.asphalt.get_faces()
	scene.roads[0][5] = {"edges":[9,10],"lines":[2]}
	var marked:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,268435456)
	check(original==marked.meshes.asphalt.get_faces(),"paint moved road collision")
	# The aerial profile's positive side for an eastbound road points south.
	var stripe := []
	for p in marked.meshes.paint.get_faces():
		if absf(p.y-.137)<.0001: stripe.append(p.z)
	check(not stripe.is_empty() and stripe.min()>100.8 and stripe.max()<101.2,"mirrored line")
	scene.roads[0][5]={"median":true}
	var divided:Dictionary = Builder.new().build(scene,200.,Vector2.ZERO,268435456)
	var strip := []
	for p in divided.meshes.paint.get_faces():
		if absf(p.y-.135)<.0001: strip.append(p.z)
	check(not strip.is_empty() and is_equal_approx(strip.max()-strip.min(),1.3),"missing median")
	check(original==divided.shapes.asphalt.get_faces(),"median changed collision")
	var elevated := Builder.new()
	elevated.span = 64.
	for i in 4225: elevated.heights.append(i%65+2*floori(float(i)/65))
	for x in [0.,.1,1.,52.5,64.]:
		for y in [0.,.7,32.,63.4,64.]:
			check(absf(elevated.height(Vector2(x,y))-(x+2*y))<.0001,"grade at %s %s"%[x,y])
	print("Mesh failures ",failures)
	quit(int(failures>0))
