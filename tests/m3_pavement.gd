extends SceneTree

# No provider fixture required. A diagonal highway crosses a narrow ridge
# and leaves the tile through two edges. Check triangle interiors as well
# as vertices, since a four-corner strip passes the latter check alone.
func _initialize():
	var scene := {"heights":[],"buildings":[],"cover":[],
		"roads":[[[0,.13],[1,.91],12,"trunk","Ridge Road",{},0]]}
	for y in 65:
		for x in 65:
			scene.heights.append(20. if x==y else .1*y)
	var builder = preload("res://live/mesh.gd").new()
	var result:Dictionary = builder.build(scene,640.,Vector2.ZERO,268435456)
	var faces:PackedVector3Array = result.meshes.asphalt.get_faces()
	var error := 0.
	var overhang := 0.
	for i in range(0,faces.size(),3):
		var center := (faces[i]+faces[i+1]+faces[i+2])/3.
		var expected:float = builder.height(Vector2(center.x,center.z))+.105
		error = maxf(error,absf(center.y-expected))
		for p in [faces[i],faces[i+1],faces[i+2]]:
			overhang = maxf(overhang,maxf(-p.x,p.x-640.))
	print("Highway triangles ",faces.size()/3," vertical error ",error," overhang ",overhang)
	quit(int(faces.is_empty() or error>.001 or overhang>.001 or scene.heights[66]!=20.))
