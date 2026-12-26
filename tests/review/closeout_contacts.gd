extends "closeout_path.gd"

func layer_height(p:Vector2,layer:String):
	var offset:Vector3=game.car.map_origin
	var skip:Array[RID]=[game.car.get_rid()]
	query.from=Vector3(p.x-offset.x,1500,p.y-offset.z)
	query.to=Vector3(p.x-offset.x,-1200,p.y-offset.z)
	for i in 8:
		query.exclude=skip
		var hit:Dictionary=space.intersect_ray(query)
		if not hit: return -INF
		if hit.collider.get_parent().name==layer: return hit.position.y
		skip.append(hit.rid)
	return -INF

func run():
	if not Geo.offline():
		quit(1)
		return
	await launch()
	if not points: return
	var known:=[Vector2(91309.41,-124225.5),Vector2(86193.85,-106509.9),Vector2(77150,-41887),Vector2(83580,-101245)]
	for target in known+[Vector2(76931,-41646),Vector2(80759,-57268)]:
		var dist:=INF
		var p:Vector2=target
		var dir:=Vector2.ZERO
		for j in range(1,points.size()):
			var q:=Geometry2D.get_closest_point_to_segment(target,points[j-1],points[j])
			if q.distance_to(target)<dist:
				p=q
				dir=points[j-1].direction_to(points[j])
				dist=q.distance_to(target)
		await focus_at(p)
		var before:Vector2=p-dir*9.
		var after:Vector2=p+dir*9.
		if not gen.available(before): await focus_at(before)
		if not gen.available(after): await focus_at(after)
		print("At ",p," heading ",dir," keys ",gen.tiles.keys())
		var nearest:=INF
		var width:=0.
		for tile in gen.tiles.values():
			for way in tile.roads:
				var a:=Vector2(way.points[0][0],way.points[0][1])
				var b:=Vector2(way.points[1][0],way.points[1][1])
				var gap:=p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))
				if gap<nearest:
					nearest=gap
					width=way.width
		print("Nearest center ",nearest," pavement width ",width)
		var worst:=0.
		var clearance:=INF
		var prior:=INF
		var spot:=Vector2.ZERO
		for i in range(-60,61):
			var q:=p+dir*float(i)*.05
			var road:float=layer_height(q,"asphalt")
			var ground:float=layer_height(q,"ground")
			var top:=maxf(road,ground)
			clearance=minf(clearance,road-ground)
			if is_finite(prior) and absf(top-prior)>worst:
				worst=absf(top-prior)
				spot=q
			if i%10==0: print("Contact ",q," ",gen.cell(q)," road ",road," ground ",ground)
			prior=top
		print("Worst 5cm step ",worst," near ",spot," minimum clearance ",clearance)
		if target in known:
			check(worst<.02 and is_finite(clearance) and clearance>.09,"abrupt step or buried road at "+str(p))
	print("Contact failures ",errors)
	quit(int(errors>0))
