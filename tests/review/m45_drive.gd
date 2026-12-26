extends SceneTree

const Geo = preload("res://places/geo.gd")
var failures := 0

func _initialize(): run.call_deferred()

func check(ok:bool,why:String):
	if not ok:
		failures += 1
		printerr("FAIL ",why)

func exercise(street:String):
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var picker = game.menu.picker
	picker.online.button_pressed=false
	picker.address.text=street
	picker.address.text_changed.emit(street)
	picker.go.pressed.emit()
	check(game.running and not game.live, "failed installed start "+street)
	if game.running and not game.live:
		var d = game.district
		var start:Vector3 = game.car.start_transform.origin
		var where:Vector2 = Geo.project(d.data.origin,preload("res://places/streets.gd").lookup(street)[0])
		var drift := Vector2(start.x,start.z).distance_to(where)
		check(drift<.2 and d.custom_start and d.available(where),"wrong anchor "+street+" "+str(drift))
		if d.custom_start:
			var road = d.roads.by_id[d.custom_start.road]
			check(road.name.to_lower()==street.get_slice(",",0).to_lower(),"snapped to "+road.name+" instead of "+street)
			var axis:Vector2=d.custom_start.direction
			var allowed := false
			for i in range(1,road.points.size()):
				var a := Vector2(road.points[i-1][0],road.points[i-1][1])
				var b := Vector2(road.points[i][0],road.points[i][1])
				if where.distance_to(Geometry2D.get_closest_point_to_segment(where,a,b))>.2: continue
				var dot := axis.dot(a.direction_to(b))
				allowed = allowed or (dot>.999 and road.forward>0) or (dot<-.999 and road.backward>0)
			check(allowed,"wrong heading "+street)
		var surfaces := {}
		for i in 180:
			if paused: break
			if i>55: game.pressed="W"
			await physics_frame
			if i>=50: surfaces[game.car.surface]=true
		var movement := start.distance_to(game.car.map_position)
		print(street," initial ",start," movement ",movement," surfaces ",surfaces," requests ",d.stream.attempts," offline ",Geo.offline())
		check(not paused and movement>4 and movement<14 and surfaces.has("asphalt") and game.car.basis.y.y>.8 and not surfaces.has("air"),"blocked "+street)
		check(d.stream.attempts==0 and (not d.extension or d.extension.attempts==0),"network "+street)
	game.free()
	paused=false
	await process_frame

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/review45"):
		quit(2)
		return
	for street in ["South 121st Street, Seattle, WA","Coal Mine Canyon Road, Elko, NV","Loose Moose Trail, Montana","Brooks Street, Missoula, MT","5th Avenue, Seattle, WA","East Idaho Street, Elko, NV"]:
		await exercise(street)
	print("Drive failures ",failures)
	quit(int(failures>0))
