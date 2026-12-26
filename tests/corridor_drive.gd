extends SceneTree

# Long distance regression drive with the actual compact. Use binary controls,
# keeping the southbound centerline just to the driver's left.
func _initialize():
	begin.call_deferred()

func begin():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var route := PackedVector2Array()
	for p in game.district.data.route: route.append(Vector2(p[0],p[1]))
	var car = game.car
	game.set_physics_process(false)
	game.set_process(false)
	var current := 1
	var last := 0
	var unpaved := 0
	var worst := 0.0
	var left_map := false
	for tick in 64000:
		await physics_frame
		var p := Vector2(car.position.x,car.position.z)
		if not game.street_map.inside(p): left_map = true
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
		if tick-last>3500 or distance>20:
			print("Lost route at ",current," ",p," speed ",car.speed_mps)
			break
		if p.distance_to(route[-1])<15: break
		var aim := near
		var index := current
		var look := 20.0
		while index<route.size()-1 and aim.distance_to(route[index])<look:
			look -= aim.distance_to(route[index])
			aim = route[index]
			index+=1
		var target := aim.move_toward(route[index],look)
		var dir := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var delta := target-p-near.direction_to(target).orthogonal()*1.8
		var steer := -atan(5.32*dir.cross(delta)/maxf(1,delta.length_squared()))
		car.command(car.speed_mps<21,false,steer>car.steer+.001,steer<car.steer-.001,false)
	var end_distance := Vector2(car.position.x,car.position.z).distance_to(route[-1])
	print("Distance from route end ",end_distance," max lateral ",worst," unpaved ticks ",unpaved," left coverage ",left_map)
	quit(int(end_distance>15 or left_map or unpaved>0))
