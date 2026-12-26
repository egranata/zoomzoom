extends SceneTree

const Geo=preload("res://places/geo.gd")
const Router=preload("res://places/router.gd")
const NW=Vector2i(3338,5681)
const HOME=Vector2i(3339,5682)
var errors:=0
var gps
var gen

func _initialize(): run.call_deferred()
func check(ok:bool,why:String):
	if not ok:
		printerr("FAIL ",why)
		errors+=1

func settle():
	var limit:=Time.get_ticks_msec()+25000
	while gps.preparing or gps.download or gps.worker:
		if Time.get_ticks_msec()>limit:
			printerr("FAIL timeout ",gps.note.text)
			quit(1)
			return
		await process_frame
	print(gps.note.text," keys ",gps.keys," held ",gps.draft.protected.keys())

func crossing_surface(path:PackedVector2Array,at:Vector2):
	gen.requested=[NW,NW+Vector2i.RIGHT,NW+Vector2i.DOWN,HOME]
	var deadline:=Time.get_ticks_msec()+12500
	while not gen.available(at) and Time.get_ticks_msec()<deadline: await process_frame
	for i in 4: await physics_frame
	check(gen.available(at),"missing loaded rail crossing")
	var space:PhysicsDirectSpaceState3D=gen.get_world_3d().direct_space_state
	var probes:=0
	var dirt:=0
	var blocked:=0
	for side in [-1.,0.,1.]:
		var prior:=Vector3.INF
		for i in range(1,path.size()):
			var a:=path[i-1]
			var b:=path[i]
			var count:=ceili(a.distance_to(b))
			for j in count:
				var p:Vector2=a.lerp(b,(j+.5)/count)+a.direction_to(b).orthogonal()*side
				if p.distance_to(at)>35.: continue
				var q:Vector3=gen.to_global(Vector3(p.x,gen.elevation(p.x,p.y),p.y))
				var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP,q-Vector3.UP))
				if not hit or not str(hit.collider.get_parent().name).begins_with("asphalt"):
					dirt+=1
					if dirt<=3: print("Pavement missing ",p)
				if prior.is_finite() and prior.distance_to(q)<4.:
					for height in [.6,1.45]:
						var h:Vector3=Vector3.UP*height
						if space.intersect_ray(PhysicsRayQueryParameters3D.create(prior+h,q+h)): blocked+=1
				prior=q
				probes+=1
	print("Crossing wheel probes ",probes," gaps ",dirt," collisions ",blocked)
	check(probes>170 and dirt==0 and blocked==0,"underpass obstacle")

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/glasgow-review"):
		quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	var offline:="--offline-cache" in args
	var legacy:="--legacy" in args
	var absent:="--no-route" in args
	var game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.photo=true
	game.menu.options.transfer=0
	game.menu.options.online=false
	game.menu.picker.online.button_pressed=false
	var start:=Geo.coordinates("48.1944337","-106.6301787")
	var goal:=Geo.coordinates("48.1915265","-106.6280947")
	game.menu.start_place(start)
	gen=game.generator()
	while paused and not gen.failure: await process_frame
	if gen.failure or not game.live:
		printerr("FAIL start ",gen.failure)
		quit(1)
		return
	for i in 2: await physics_frame
	gps=game.gps
	gps.open()
	# Allow the local importer, with no transfer allowance for new downloads.
	gen.settings.transfer=0
	gps.picker.online.button_pressed=not offline
	gps.picker.fill(goal)
	gps.picker.submit()
	await settle()
	for step in 3:
		if gps.pending or not gps.prepare.visible: break
		if gps.prepare.text.begins_with("Retry"): break
		if not absent:
			for k in gps.keys:
				check(k.x in [3338,3339] and k.y in [5681,5682],"unneeded tile "+str(k))
		gps.prepare.pressed.emit()
		await settle()
	check(gen.attempts==0 and gen.transferred==0,"contacted provider")
	if absent:
		check(not gps.pending and not gps.begin.visible and not gps.route,"disconnected route offered")
		check(not gen.preparing_drive,"stuck preparing")
	else:
		check(gps.pending and gps.begin.visible,"Glasgow unreachable")
		if gps.pending:
			var path:PackedVector2Array=gps.pending.points
			var closest:=INF
			var crossing:Vector2=gen.base(HOME)+Vector2(-301,-37)
			for i in range(1,path.size()):
				closest=minf(closest,crossing.distance_to(Geometry2D.get_closest_point_to_segment(crossing,path[i-1],path[i])))
			print("GPS ",gps.pending.length," m, snap ",gps.pending.snap," m, crossing ",closest," m, count ",path.size())
			check(gps.pending.length>1300 and gps.pending.length<2400 and gps.pending.snap<45,"implausible route")
			check(closest>200 if legacy else closest<6,"unexpected crossing")
			var metres:=0.
			for i in range(1,path.size()): metres+=path[i-1].distance_to(path[i])
			check(absf(gps.pending.length-metres)<.1,"biased displayed distance")
			check(gps.draft.protected.size()==4,"incomplete detour cache")
			var groups:Array=gps.draft.roads.values()
			var reverse:=Router.new().solve(path[-1],path[0],groups)
			check(reverse.get("length",0)>1300,"missing reverse drive")
			var cut:=[]
			var loops:=[]
			for group in groups:
				var keep:=[]
				var reduced:=[]
				for r in group:
					var a:=Vector2(r.points[0][0],r.points[0][1])
					var b:=Vector2(r.points[1][0],r.points[1][1])
					if crossing.distance_to(Geometry2D.get_closest_point_to_segment(crossing,a,b))>6:
						keep.append(r)
						# 4th Street has its own real surface rail crossing.
						var fourth:Vector2=gen.base(HOME)+Vector2(-86,73)
						if fourth.distance_to(Geometry2D.get_closest_point_to_segment(fourth,a,b))>4: reduced.append(r)
				cut.append(keep)
				loops.append(reduced)
			check("length" in Router.new().solve(path[0],path[-1],cut),"lost 4th Street detour")
			check("error" in Router.new().solve(path[0],path[-1],loops),"invented rail crossing")
			gps.begin.pressed.emit()
			check(not paused and gps.destination and gps.guidance.visible and gen.route==path,"navigation did not start")
			if not legacy: await crossing_surface(path,crossing)
			gps.open()
			gps.cancel.pressed.emit()
			check(not paused and not gps.route and gen.route.is_empty() and not gps.guidance.visible,"cancel left stale navigation")
	print("Glasgow failures ",errors)
	quit(int(errors>0))
