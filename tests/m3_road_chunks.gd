# Run with .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/m3_road_chunks.gd"
extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, message: String):
	if not ok:
		printerr("FAIL ", message)
		failures += 1

func way(id: String, x: float, z: float, length: float, bridge := false) -> Dictionary:
	var tags := {"highway":"motorway","ref":"I 90"}
	if bridge:
		tags.bridge = "yes"
		tags.layer = "1"
	return {"id":id,"name":"Test road","tags":tags,"nodes":[str(z),str(z+length)],
			"points":[[x,z],[x,z+length]],"lanes":2,"backward":0,"forward":2,"width":7.0}

func run():
	var roads = load("res://roads.gd").new()
	root.add_child(roads)
	roads.build({"roads":[],"origin":{"id":"base"},"junctions":[],"connectors":[]},
			func(_x,_z): return 0.0)
	for direction in [1,-1,1]:
		var z: float = 86000.0*direction
		var a := way("a",3120.45,z,1200)
		var b := way("b",3120.45,z+1200,56,true)
		var c := way("c",3120.45,z+1256,310)
		var d := way("d",3140.45,z,1200)
		var node := {"id":c.nodes[-1],"roads":["c","missing"],"point":c.points[-1],"signal":true}
		check(roads.inject_chunk("one",{"roads":[a,d]}),"add shared owner")
		# A second carriageway occupies the old fixed-limit fallback. The
		# mast must clear its paved shoulder, even with identical road names.
		var base := Vector2(3132,z+32)
		var offset: float = roads._pole_offset(base,Vector2.RIGHT,3.5)
		check(is_finite(offset) and base.x+offset>3140.45+3.5+1.2,"clear adjacent carriageway")
		check(roads.inject_chunk("two",{"roads":[a,b,c],"junctions":[node]}),"add bridge")
		check(roads.inject_chunk("three",{"roads":[b,c],"junctions":[node]}),"add shared bridge")
		check(not roads.inject_chunk("two",{"roads":[]}),"reject duplicate key")
		roads.update_focus(Vector2(3120,z+1200))
		check(roads.retire_chunk("one"),"drop one of two references")
		check(roads.retire_chunk("two"),"retire approach")
		check(roads.inject_chunk("one",{"roads":[a]}),"restore approach")
		roads.update_focus(Vector2(3120,z+1200))
		for i in 3: await physics_frame
		check(roads.loaded.has("a") and not roads.loaded.has("d"),"reload only remaining way")
		check(roads.deck_height(Vector2(3120.45,z+1200),"a")>5.5,"approach reaches deck")
		var gaps := 0
		for i in 15661:
			var p := Vector2(3120.45+1.4*sin(i*.007),z+i*.1)
			var h: float = roads.deck_height(p,"a" if i<=12000 else ("b" if i<=12560 else "c"))
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x,h+1,p.y),Vector3(p.x,h-1,p.y))
			var hit := root.world_3d.direct_space_state.intersect_ray(q)
			if hit.is_empty() or absf(hit.position.y-h)>.025: gaps += 1
		print("z=",z," gaps ",gaps," of 15661")
		check(gaps == 0,"continuous collision across long road and bridge")
		check(roads.retire_chunk("three"),"release bridge")
		check(roads.approaches_90.is_empty(),"release approach height")
		check(roads.retire_chunk("one"),"release final chunk")
		roads.update_focus(Vector2(3120,z+1200))
		for index in ["by_id","active_cells","blocks","references","grid","ends","signal_blocks",
				"road_refs","signal_refs","elevated","chunks","loaded"]:
			check(roads.get(index).is_empty(),"stale "+index)
		check(not roads.retire_chunk("three"),"ignore repeated release")
	# A loop ramp begins on the bridge and passes underneath it later.
	var loop := way("loop",1000.,20056.,300.)
	loop.tags.highway = "motorway_link"
	loop.points = [[1000.,20056.],[1000.,20356.],[1200.,20356.],[1200.,20028.],[850.,20028.]]
	loop.nodes = [str(20056.),"j","k","l","m"]
	var deck := way("deck",1000.,20000.,56.,true)
	check(roads.inject_chunk("loop",{"roads":[deck,loop]}),"loop ramp mounted")
	check(roads.deck_height(Vector2(1000,20056),"loop")>5.5,"loop departure meets deck")
	check(roads.deck_height(Vector2(1000,20028),"loop")<0.1,"loop return below deck")
	check(roads.retire_chunk("loop"),"release loop ramp")
	quit(int(failures>0))
