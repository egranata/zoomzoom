extends RefCounted

# One low, many-stemmed plant shared by all the dry basin tiles.
var shrub: ArrayMesh

func _init():
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9367
	for i in 15:
		var heading := Basis(Vector3.UP,2.4*i)
		var extent := rng.randf_range(.18,.68)
		var peak := heading*Vector3(extent,.95-extent*.6+rng.randf_range(-.19,.19),0)
		for j in 3:
			var blade := heading*Vector3(0,0,.18).rotated(Vector3.UP,j*TAU/3.)
			st.set_color(Color(.22,.16,.085))
			st.add_vertex(Vector3(0,-.15,0))
			st.set_color(Color(.56,.52,.39))
			st.add_vertex(peak*.68+blade)
			st.set_color(Color(.92,.94,.72))
			st.add_vertex(peak)
	st.generate_normals()
	shrub = st.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color("696b56")
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1
	shrub.surface_set_material(0,material)

func scatter(district, key: Vector2i, tile: Node3D):
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = shrub
	batch.instance_count = 300
	var placed := 0
	for i in 300:
		var p := (Vector2(key)+Vector2(rng.randf(),rng.randf()))*250.
		if district.roads._occupied(p,"",3.): continue
		var h: float = district.elevation(p.x,p.y)
		var s := rng.randf_range(.32,1.05)
		var basis := Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.28,rng.randf_range(.67,1.2),1.28)*s)
		batch.set_instance_transform(placed,Transform3D(basis,Vector3(p.x,h-.09,p.y)))
		batch.set_instance_color(placed,Color("87926e").lerp(Color("d9b685"),rng.randf()))
		placed+=1
	if not placed: return
	batch.visible_instance_count = placed
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.visibility_range_end = 480
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tile.add_child(instance)
