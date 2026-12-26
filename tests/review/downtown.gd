extends "controls.gd"

# Read complete tiles only. Far chunks stream incrementally in the background.
func census() -> Array:
	var d = game.district
	var at: Vector3 = game.car.start_transform.origin
	var walls := 0
	var trim := 0
	var solids := 0
	var labels := 0
	var tags := {}
	var valid := true
	for key in d.resident:
		if d.tile_center(key).distance_to(Vector2(at.x,at.z)) >= 405: continue
		for item in d.resident[key].get_children():
			if item is Label3D:
				labels += 1
				valid = valid and item.position.is_finite() and item.text.length()>0
			if item is StaticBody3D and item.name.begins_with("Buildings"):
				solids += item.get_child(0).shape.get_faces().size()
			if not item is MeshInstance3D: continue
			var shell: bool = item.name.begins_with("Buildings")
			if not shell and not item.name.begins_with("Windows"): continue
			var arrays = item.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for v in verts:
				if not v.is_finite(): valid = false
			if shell:
				walls += verts.size()
				for uv in arrays[Mesh.ARRAY_TEX_UV2]: tags[roundi(uv.y)] = true
			else:
				trim += verts.size()
	var kinds: Array = tags.keys()
	kinds.sort()
	print("Wall / detail / collision vertices, labels, materials ",[walls,trim,solids,labels,kinds])
	check(valid and solids==walls,"Finite geometry, only building shells collide")
	return [walls,trim,solids,labels,kinds]

# Isolate one shop against a flat wall. A column in front of the door
# would intersect the test ray at handle height, between the two handles.
func door_clearance():
	var d = game.district
	var prev = d.details
	var tile = d.tile_root
	d.tile_root = Node3D.new()
	for width in [4.,6.4,9.6,12.8,32.]:
		d.details = SurfaceTool.new()
		d.details.begin(Mesh.PRIMITIVE_TRIANGLES)
		d.shopfront(Vector3.ZERO,Vector3.BACK,width,Color.RED,7,"Test")
		var vertices: PackedVector3Array=d.details.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var clear := true
		for i in range(0,vertices.size(),3):
			var hit = Geometry3D.ray_intersects_triangle(Vector3(.08,1.45,3),Vector3.FORWARD,vertices[i],vertices[i+1],vertices[i+2])
			if hit!=null and hit.z>.13: clear=false
		check(clear,"No post blocking glass at width "+str(width))
	d.tile_root.free()
	d.tile_root=tile
	d.details=prev

func begin():
	change_scene_to_file("res://main.tscn")
	await wait_ticks(6)
	game = current_scene
	var first := []
	for start in ["ElkoCityPin","ElkoHills","Brooks","ElkoCity"]:
		await choose("Missoula" if start=="Brooks" else "Elko")
		await choose(start)
		await wait_ticks(35)
		check(game.running and not paused,"Live "+start)
		var found := census()
		if start.begins_with("ElkoCity"):
			check(found[0]==7023 and found[1]>18750 and found[3]>26 and 5 in found[4],"More downtown detail, same shell count")
			if first.is_empty():
				first=found
				door_clearance()
			else: check(found==first,"Downtown rebuild matches after switching regions")
			var p: Vector3=game.car.position
			await tap(KEY_C)
			send(KEY_W,true)
			var dirt := 0
			for i in 400:
				if i==128: await tap(KEY_C)
				if game.car.surface!="asphalt": dirt+=1
				await physics_frame
			send(KEY_W,false)
			print("Moved ",game.car.position.distance_to(p)," m, dirt ticks ",dirt)
			check(not paused and dirt==0 and game.car.position.distance_to(p)>60,"Drive through downtown on pavement")
			await hold(KEY_R,70)
			check(game.car.position.distance_to(p)<1,"Recover downtown")
		else:
			check(5 not in found[4],"No downtown glass in "+start)
		await tap(KEY_ESCAPE)
		await tap(KEY_ESCAPE)
		check(is_instance_valid(game.menu) and not paused,"Returned to selector")
	print("Failures ",failures)
	quit(int(failures>0))
