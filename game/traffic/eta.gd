extends RefCounted

# Route speeds are metres per second, one per segment. Old saved trips lack
# them. Count each nearby car once even when tile seams split a short queue.
static func estimate(route:Dictionary,index:int,first:Vector2,traffic) -> float:
	var points:PackedVector2Array = route.points
	var speeds = route.get("speeds",null)
	var density:float = traffic.density if traffic else 0.
	var seconds := 0.
	var scanned := 0.
	var seen := {}
	var a := first
	for i in range(index+1,points.size()):
		var b := points[i]
		var distance := a.distance_to(b)
		var speed := 20. if route.has("turns") else 10.
		if speeds is PackedFloat32Array and i<=speeds.size() and is_finite(speeds[i-1]):
			speed = clampf(speeds[i-1],1.,38.)
		# Estimate flow beyond the simulation radius from road speed
		# and chosen density. Local queues add measured slowdown.
		seconds += distance/speed*(1.+density*(.045 if speed>20. else .12))
		var heading := a.direction_to(b)
		if i<points.size()-1 and heading.dot(b.direction_to(points[i+1]))<.8:
			seconds += 3.+density*2.
		if density>0. and scanned<300.:
			for car in traffic.cars:
				if seen.has(car) or heading.dot(car.forward)<.8: continue
				var p := Vector2(car.at.x,car.at.z)
				var offset := (p-a).dot(heading)
				if offset<0. or offset>distance or scanned+offset>300.: continue
				if absf((p-a).cross(heading))>5.: continue
				seen[car] = true
				seconds += clampf(1.-car.speed/speed,0.,1.)*3.
		scanned += distance
		a = b
	return seconds

static func arrival(seconds:float) -> String:
	var now := Time.get_time_dict_from_system()
	var minute := (int(now.hour)*60+int(now.minute)+ceili((now.second+seconds)/60.))%1440
	return "ETA %02d:%02d"%[minute/60,minute%60]
