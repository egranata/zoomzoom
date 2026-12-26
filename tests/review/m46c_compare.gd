extends SceneTree
# Read-only physical scan of both complete interchanges, including
# unmodified neighbors and previously installed approach links.
const District=preload("res://missoula.gd")
const SITES=[Vector2(1030,-2210),Vector2(12125,4745)]
var seen:=0
var faults:={}
var failures:=0

func _initialize(): run.call_deferred()

func v(a:Array) -> Vector2:
	return Vector2(a[0],a[1])

func scan(d,site:Vector2,r:Dictionary,lane:int,side:float):
	var space:PhysicsDirectSpaceState3D=d.get_world_3d().direct_space_state
	var prev:=Vector3.INF
	var offset:float=r.width*((lane+.5)/r.lanes-.5)+side
	for i in range(1,r.points.size()):
		var a:=v(r.points[i-1])
		var b:=v(r.points[i])
		var n:=ceili(a.distance_to(b)/1.5)
		for j in n:
			var p:=a.lerp(b,(j+.5)/n)+a.direction_to(b).orthogonal()*offset
			if p.distance_to(site)>310.:
				prev=Vector3.INF
				continue
			var y:float=d.roads.deck_height(p,r.id)
			var q:=Vector3(p.x-site.x,y,p.y-site.y)
			var code:="%s/%s/%s/%s/%s"%[r.id,lane,side,i,j]
			seen+=1
			var down:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.3,q-Vector3.UP*.35))
			if not down or down.collider.get_meta("surface","asphalt")=="dirt":
				faults[code+"/pavement"]=[p.x,p.y]
			var up:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.32,q+Vector3.UP*1.65))
			if up: faults[code+"/low"]=[p.x,p.y,up.collider.name,up.position.y-y]
			if r.get("covered",false):
				var roof:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*1.65,q+Vector3.UP*6.))
				if not roof or roof.position.y-y<3.5: faults[code+"/roof"]=[p.x,p.y]
			if prev.is_finite():
				var run:=Vector2(prev.x-q.x,prev.z-q.z).length()
				if absf(prev.y-y)>.22*run+.04: faults[code+"/grade"]=[p.x,p.y,absf(prev.y-y)/maxf(run,.01)]
				for h in [.55,1.4]:
					var rise:Vector3=Vector3.UP*h
					var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(prev+rise,q+rise))
					if hit: faults[code+"/wall"+str(h)]=[p.x,p.y,hit.collider.name,hit.normal.y]
			prev=q

func run():
	var output:=OS.get_environment("M46C_OUTPUT")
	if not output.is_absolute_path() or FileAccess.file_exists(output) or not OS.get_environment("XDG_DATA_HOME"):
		quit(2)
		return
	var d=District.new(false,true)
	root.add_child(d)
	var ways:={}
	for site in SITES:
		d.focus(site,true)
		d.position=-Vector3(site.x,0,site.y)
		for i in 4: await physics_frame
		for r in d.roads.by_id.values():
			var near:=false
			for i in range(1,r.points.size()):
				if Geometry2D.get_closest_point_to_segment(site,v(r.points[i-1]),v(r.points[i])).distance_to(site)<320.:
					near=true
					break
			if not near: continue
			ways[r.id]=true
			for lane in int(r.lanes):
				for side in [-.77,.77]: scan(d,site,r,lane,side)
		print(site," cumulative samples ",seen," flags ",faults.size())
	var f:=FileAccess.open(output,FileAccess.WRITE)
	f.store_string(JSON.stringify({"flags":faults,"samples":seen,"ways":ways.keys()}))
	f.close()
	if d.stream.attempts: failures+=1
	d.free()
	quit(int(failures>0))
