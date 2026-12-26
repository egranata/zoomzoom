extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	var d = game.district
	d.driver = null
	var baseline := []
	var failed := false
	for lap in 5:
		for i in [1,3,2,0]:
			var p: Vector2 = d.start_points[i]
			d.focus(p,true)
			if not d.available(p) or not game.street_map.inside(p): failed=true
			for frame in 8: await physics_frame
		var counts := [d.stream.active.size(),d.catalog.size(),d.road_edges.size(),game.street_map.grid.size(),d.terrain_grid.active.size(),d.terrain_bodies.size(),d.roads.by_id.size()]
		if baseline.is_empty(): baseline=counts
		if baseline!=counts: failed=true
		print("lap ",lap+1," retained ",counts," nodes ",get_node_count()," static ",OS.get_static_memory_usage())
	print(d.stream.stats)
	quit(int(failed))
