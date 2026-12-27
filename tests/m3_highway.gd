extends SceneTree

# Long distance regression drive with the actual compact. Use binary controls,
# following the outward lane and centering on one-lane ramps.
func _initialize():
	begin.call_deferred()

func begin():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var route := PackedVector2Array()
	var region := "mission" if game.approach==14 else "bitterroot"
	var path := "res://m3/"+region+".json"
	var nevada: bool = game.district.elko
	if nevada: path = ProjectSettings.globalize_path("res://").path_join("../.deps/geo/elko/elko.json").simplify_path()
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	if nevada and game.approach==1:
		source.route = source.west
		source.route_edges = source.west_edges
	var speed := 29.0 if nevada else 16.0
	for p in source.route: route.append(Vector2(p[0],p[1]))
	var single := {}
	for road in source.roads:
		if road.lanes==1: single[road.id] = true
	var m7 := "--conditions" in OS.get_cmdline_user_args()
	if m7: load(ProjectSettings.globalize_path("res://").path_join("../tests/conditions7.gd")).configure(game.conditions)
	var car = game.car
	game.set_physics_process(false)
	game.set_process(false)
	var current := 1
	var start := Vector2(car.start_transform.origin.x,car.start_transform.origin.z)
	var best := INF
	for i in range(1,route.size()):
		var d := start.distance_to(Geometry2D.get_closest_point_to_segment(start,route[i-1],route[i]))
		if d<best:
			current=i
			best=d
	var last := 0
	var unpaved := 0
	var worst := 0.0
	var left_map := false
	for tick in 440000:
		await physics_frame
		if m7:
			game.conditions.advance(1./60.)
			car.wetness = game.conditions.weather.wetness
		var p := Vector2(car.position.x,car.position.z)
		if not game.district.available(p) or not game.street_map.inside(p): left_map = true
		while current<route.size()-1 and (route[current]-p).dot(route[current]-route[current-1])<0:
			current += 1
			last = tick
		var near := Geometry2D.get_closest_point_to_segment(p,route[current-1],route[current])
		var distance := p.distance_to(near)
		worst = maxf(worst,distance)
		if tick>30 and car.surface!="asphalt":
			if unpaved%5==0: print("off ",tick," ",p," surf ",car.surface," d ",distance," node ",current)
			unpaved+=1
		if tick%3000==0: print(tick, "  ",p, "  ",current, "  ",car.surface)
		if tick-last>7000 or distance>20:
			print("Lost route at ",current," ",p," speed ",car.speed_mps)
			break
		if p.distance_to(route[-1])<15: break
		var aim := near
		var index := current
		var look := 26.0 if nevada else 15.0
		while index<route.size()-1 and aim.distance_to(route[index])<look:
			look -= aim.distance_to(route[index])
			aim = route[index]
			index+=1
		var target := aim.move_toward(route[index],look)
		var dir := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var offset := 0.0 if single.has(source.route_edges[current-1]) else 1.65
		if single.has(source.route_edges[index-1]): offset = 0.0
		var delta := target-p-near.direction_to(target).orthogonal()*offset
		var steer := -atan(5.32*dir.cross(delta)/maxf(1,delta.length_squared()))
		car.command(car.speed_mps<speed,car.speed_mps>speed+1,steer>car.steer+.001,steer<car.steer-.001,false)
	print(game.district.stream.stats)
	if m7: print("Final wetness ",car.wetness)
	var end_distance := Vector2(car.position.x,car.position.z).distance_to(route[-1])
	print("Distance from route end ",end_distance," max lateral ",worst," unpaved ticks ",unpaved," left coverage ",left_map)
	quit(int(end_distance>15 or left_map or unpaved>0))
