extends RefCounted

# Chart coordinates throughout. Check the support and body separately so
# an overpass, roof or parked vehicle can't stand in for clear pavement.
static func clear_pose(car, pose:Transform3D, traffic, paved:=true) -> bool:
	var space:PhysicsDirectSpaceState3D = car.get_world_3d().direct_space_state
	var local := pose.translated(-car.map_origin)
	var ground := 0.
	for mount in car.WHEELS:
		var p:Vector3 = local*mount
		var ray := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.1,p-Vector3.UP*1.15,1,[car.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit or hit.normal.y<.88 or p.y-hit.position.y<.37: return false
		ground += hit.position.y*.25
		if paved and hit.collider.get_meta("surface","asphalt")!="asphalt": return false
	var box := BoxShape3D.new()
	# Cover the entire chassis sweep as suspension settles.
	var bottom := minf(local.origin.y-.55,ground)+float(car.spec.clearance)-.025
	var top := maxf(local.origin.y,ground+.55)+.95
	box.size = Vector3(car.spec.size.x+.2,top-bottom,car.spec.size.z+.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = local.translated(Vector3.UP*((bottom+top)*.5-local.origin.y))
	query.collision_mask = 3
	query.exclude = [car.get_rid()]
	if not space.intersect_shape(query,1).is_empty(): return false
	if traffic:
		for other in traffic.cars:
			if pose.origin.distance_to(other.at)<5.: return false
	return true

static func tow(game) -> bool:
	var car = game.car
	if car.reset_pending or car.linear_velocity.length()>1.: return false
	var here := Vector2(car.map_position.x,car.map_position.z)
	var stations:Dictionary = game.station_points()
	var candidates := stations.keys()
	candidates.sort_custom(func(a,b): return here.distance_squared_to(a)<here.distance_squared_to(b))
	# When no local pump is clear, try the installed regional service stop.
	if game.district and not game.live:
		var backup := Vector2(-755.92,-345.4) if game.district.seattle else (
			Vector2(-272.573,-1632.934) if game.district.stream.grid else Vector2(-8794.191,65977.363))
		candidates.append(backup)
	for point in candidates:
		if game.district:
			if game.live and not game.district.available(point): continue
			game.district.focus(point,true)
			if not game.district.available(point): continue
			stations = game.station_points()
			if not stations.has(point):
				var found := false
				for p in stations:
					if p.distance_to(point)<4.:
						found = true
						break
				if not found: continue
		for offset in [Vector2.RIGHT*2.7,Vector2.LEFT*2.7,Vector2.DOWN*2.7,Vector2.UP*2.7,Vector2.ZERO]:
			var at:Vector2 = point+offset
			var height:float = game.district.elevation(at.x,at.y) if game.district else 0.
			for angle in [0.,PI/2]:
				var pose := Transform3D(Basis(Vector3.UP,angle),Vector3(at.x,height+.66,at.y))
				if not clear_pose(car,pose,game.traffic): continue
				if game.district:
					if not game.local_stop(pose): continue
				else:
					car.recover_at(pose)
				car.damage = 0.
				return true
	if game.district: game.district.focus(here,true)
	return false
