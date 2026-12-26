extends SceneTree

const Terrain = preload("res://terrain_grid.gd")
const POINTS = [Vector2.ZERO,Vector2(-3008,12115.6),Vector2(-4632.26,-11295.63),
	Vector2(-8822,65566.23),Vector2(-9209.2,-95360.4)]

func _initialize():
	run.call_deferred()

func run():
	var valley: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://valley.json"))
	assert(Terrain.valid())
	var scratch := "user://terrain-%d.tmp" % OS.get_process_id()
	var bytes := FileAccess.get_file_as_bytes(Terrain.SOURCE)
	bytes[8765] ^= 4
	var file := FileAccess.open(scratch,FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	for path in [scratch,scratch+".missing",Terrain.SOURCE]:
		var grid := Terrain.new()
		grid.configure(valley.corridor,path)
		assert(grid.samples.is_empty()==(path!=Terrain.SOURCE))
		var scene := Node3D.new()
		root.add_child(scene)
		var bodies := {}
		var ground := ShaderMaterial.new()
		ground.shader = load("res://valley.gdshader")
		for p in POINTS:
			if grid.samples.is_empty() and abs(p.y)>16000: continue
			grid.focus(scene,p,ground,bodies)
			assert(grid.active.size()<=225 and bodies.size()<=16)
			await physics_frame
			await physics_frame
			for q in [p,p+Vector2(42.3,258.2),p+Vector2(-678.5,-279.3)]:
				var y := grid.at(q.x,q.y)-.085
				var a := Vector3(q.x,y+10,q.y)
				var result := scene.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(a,a-Vector3.UP*20))
				assert(not result.is_empty())
				assert(abs(result.position.y-y)<.01)
				assert(result.collider.get_meta("surface")=="dirt")
		scene.queue_free()
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(scratch))
	print("Terrain samples, dirt collisions and missing/corrupt fallback passed.")
	quit()
