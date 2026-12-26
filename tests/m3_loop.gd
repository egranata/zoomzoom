extends SceneTree
# Check both travel lanes at 3 m intervals along every named piece of the loop.
func _initialize(): run.call_deferred()

func run():
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://m3/bitterroot.json"))
	var d := preload("res://missoula.gd").new()
	root.add_child(d)
	var space := root.world_3d.direct_space_state
	var last := Vector2.INF
	var ways := 0
	var errors := 0
	var samples := 0
	for road in source.roads:
		if not road.name in ["Sweeney Creek Loop","Upper Sweeney Creek Loop"]: continue
		ways+=1
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			var count := ceili(a.distance_to(b)/3)
			for j in count+1:
				var mid := a.lerp(b,float(j)/count)
				if last.distance_to(mid)>200:
					d.focus(mid,true)
					await physics_frame
					await physics_frame
					last=mid
				for side in [-1,1]:
					var p := mid+a.direction_to(b).orthogonal()*float(side)*1.25
					var at := Vector3(p.x,d.roads.deck_height(p,road.id),p.y)
					var result := space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP,at+Vector3.DOWN))
					samples+=1
					if not d.stream.required.has(Vector2i((p/250).floor())) or not d.available(p) or not result or result.collider.get_meta("surface","")!="asphalt":
						errors+=1
						if errors<6: print("Gap ",road.id," ",p)
	print(ways," pieces, ",samples," probes, ",errors," errors")
	quit(int(ways<6 or errors>0))
