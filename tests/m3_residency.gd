extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var district := preload("res://missoula.gd").new()
	root.add_child(district)
	var map := preload("res://street_map.gd").new()
	map.district = district
	map.visible = false
	root.add_child(map)
	var initial := []
	var failed := false
	for lap in 5:
		for location in [13,14,15,12,0]:
			var spawn := district.spawn(location)
			var p := Vector2(spawn.origin.x,spawn.origin.z)
			if not map.inside(p) or not district.available(p): failed = true
			for i in 4: await physics_frame
		var counts := [district.stream.active.size(),district.catalog.size(),district.road_edges.size(),map.grid.size(),district.terrain_grid.active.size(),district.terrain_bodies.size()]
		if initial.is_empty(): initial = counts
		if initial!=counts: failed = true
		print("lap ",lap+1," retained ",counts," nodes ",get_node_count()," static bytes ",OS.get_static_memory_usage())
	print(district.stream.stats)
	quit(int(failed))
