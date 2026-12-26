extends "m310_ui.gd"

var gen
var d
var space
var hits:=0
var lost:=0
var dirt:=0
var dirt_run:=0.
var longest:=0.
var largest:=0.
var steep:=0
var length:=0.
var high:=[]
var mounts:=[]
var peak:=0
var points:PackedVector2Array
var previous:=INF
var focus_point:=Vector2.INF
var repositions:=0
var worst_at:=Vector2.ZERO
var worst_dirt:=Vector2.ZERO
var missing:={}
var query:=PhysicsRayQueryParameters3D.new()

func launch():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.start_place(Geo.places()[10])
	for i in 5: await physics_frame
	menu=game.gps
	picker=menu.picker
	gen=game.generator()
	d=game.district
	space=game.car.get_world_3d().direct_space_state
	query.exclude=[game.car.get_rid()]
	menu.open()
	type_into(picker.address,"Jackpot, NV")
	picker.submit()
	if not menu.trip_path:
		printerr("No cached guide")
		quit(1)
		return
	points=menu.trip_path.points
	gen.settings.photo=false
	menu.panel.hide()
	print("Route points ",points.size()," bounds ",d.terrain_grid.bounds)
	gen.roads_added.connect(func(id,_roads): mounts.append(id))

func focus_at(p:Vector2):
	var car=game.car
	car.position=Vector3(p.x,20,p.y)-car.map_origin
	var before:Vector3=car.map_origin
	game.rebase()
	if car.map_origin!=before: repositions+=1
	d.focus(p,true)
	focus_point=p
	gen.next_update=0
	if not gen.available(p): gen.focus(p,true)
	var deadline:=Time.get_ticks_msec()+6000
	while not gen.available(p) and Time.get_ticks_msec()<deadline:
		await process_frame
		if gen.failed.has(gen.cell(p)): break
	peak=maxi(peak,gen.tiles.size())
	await physics_frame
	if not gen.available(p) or not d.stream.available(p):
		var k:Vector2i=gen.cell(p)
		if not missing.has(k): printerr("Missing ",k," ",p," ",gen.failure)
		missing[k]=true

func probe(p:Vector2,step:float):
	var off:Vector3=game.car.map_origin
	query.from=Vector3(p.x-off.x,1500,p.y-off.z)
	query.to=Vector3(p.x-off.x,-1200,p.y-off.z)
	var hit:Dictionary=space.intersect_ray(query)
	if not hit:
		lost+=1
		if lost<=6: print("No hit ",length," ",p," key ",gen.cell(p))
		previous=INF
		return
	hits+=1
	var surface=hit.collider.get_meta("surface","asphalt")
	var height:float=hit.position.y
	if surface=="dirt":
		dirt+=1
		dirt_run+=step
		if dirt_run>longest:
			longest=dirt_run
			worst_dirt=p
	else:
		if dirt_run>30.: print("Dirt span ",dirt_run," ending at ",length," ",p," ",gen.cell(p))
		dirt_run=0
	if is_finite(previous):
		var dy:=absf(height-previous)
		if dy>largest:
			largest=dy
			worst_at=p
		if dy>.4:
			steep+=1
			high.append([dy,length,p,gen.cell(p),previous,height,surface,hit.collider.get_parent().name])
	previous=height

func run():
	if not Geo.offline():
		quit(1)
		return
	await launch()
	if not points: return
	for i in range(1,points.size()):
		var a:=points[i-1]
		var b:=points[i]
		var steps:=maxi(1,ceili(a.distance_to(b)))
		var step:=a.distance_to(b)/steps
		for j in range(steps):
			var p:=a.lerp(b,float(j)/steps)
			if p.distance_to(focus_point)>180 or not gen.available(p): await focus_at(p)
			probe(p,step)
			length+=step
		if i%100==0: print("Progress ",i," ",length," hit ",hits," lost ",lost," dirt ",dirt," longest ",longest," peak dy ",largest," at ",worst_at)
	high.sort_custom(func(a,b):return a[0]>b[0])
	for item in high.slice(0,12): print("Large ",item)
	print("Coverage ",length," hits ",hits," lost ",lost," dirt ",dirt," longest ",longest," near ",worst_dirt," steep ",steep," max ",largest," at ",worst_at)
	print("Streaming mounts ",mounts.size()," peak ",peak," shifts ",repositions," misses ",missing.size()," attempts ",gen.attempts+d.stream.attempts)
	quit(int(lost>0 or not missing.is_empty() or gen.attempts+d.stream.attempts>0 or largest>.4 or hits<185000 or dirt>hits*.001 or longest>60.))
