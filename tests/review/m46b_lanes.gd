extends SceneTree

const District = preload("res://missoula.gd")
const Router = preload("res://places/router.gd")
# Each row runs from a previously installed approach to the exit beyond
# the new bore(s). The cross streets must remain physically separate.
const AREAS := {
	Vector2(1420,-6670):[
		[["4729715","4722412","439148783"],["439148787","4722415","4722416"]],
		["8165855","39707693","398813069","728981253"]],
	Vector2(11030,1060):[
		[["1165641298","30617899","966771537","30617902"]],
		["111868971","365781621","30614981","428073560"]],
	Vector2(1940,3575):[
		[["437530484","4810356","4725280"]],
		["49394439","879681128","1507620853"]],
	Vector2(7390,3740):[
		[["621898611","621898610","14382132"]],
		["364419111"]],
	Vector2(7850,4010):[
		[["160643782","160634187","160634196"]],
		["398440293","344287109","610552361"]]
}
var failures:=0
var samples:=0
var wall_hits:=0

func _initialize(): run.call_deferred()

func check(ok:bool,msg:String):
	if not ok:
		failures+=1
		if failures<16: printerr("FAIL ",msg)

func point(p:Array) -> Vector2:
	return Vector2(p[0],p[1])

func scan(d,at:Vector2,r:Dictionary,side:float,bore:bool):
	var space:PhysicsDirectSpaceState3D=d.get_world_3d().direct_space_state
	var prev:=Vector3.INF
	var n:=0
	var gaps:=0
	var blocked:=0
	var lids:=0
	var worst:=0.
	var location:=Vector2.ZERO
	for i in range(1,r.points.size()):
		var a:=point(r.points[i-1])
		var b:=point(r.points[i])
		var count:=ceili(a.distance_to(b)/1.35)
		for j in count:
			var p:=a.lerp(b,(j+.5)/count)+a.direction_to(b).orthogonal()*side
			if p.distance_to(at)>235.: continue
			p.x+=r.get("east_shift",0.)
			var y:float=d.roads.deck_height(p,r.id)
			var q:=Vector3(p.x-at.x,y,p.y-at.y)
			var below:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.55,q-Vector3.UP*.55))
			n+=1
			if not below or below.collider.get_meta("surface","asphalt")!="asphalt":
				gaps+=1
			if bore:
				var above:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.6,q+Vector3.UP*7.))
				if not above or above.position.y-y<3.: lids+=1
			if prev.is_finite():
				for h in [.65,1.4]:
					var up:Vector3=Vector3.UP*h
					var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(prev+up,q+up))
					if hit:
						if blocked<2: print("HIT ",r.id," ",at," ",hit.position," h ",h," ",hit.collider.name," normal ",hit.normal)
						location=p
						blocked+=1
				var grade:=absf(prev.y-y)/maxf(.01,Vector2(q.x-prev.x,q.z-prev.z).length())
				worst=maxf(worst,grade)
			prev=q
	samples+=n
	wall_hits+=blocked
	if gaps or blocked or lids or worst>.2:
		print(r.id," side ",side," samples ",n," gaps ",gaps," blocked ",blocked," at ",location," lids ",lids," grade ",worst)
	check(n>0 and gaps==0 and blocked==0 and lids==0 and worst<.23,"lane "+r.id+" "+str(side))

func route(d,at:Vector2,path:Array):
	var rows:=[]
	for id in path:
		rows.append(d.roads.by_id[id])
	var a:=point(rows[0].points[-2]).lerp(point(rows[0].points[-1]),.5)
	var b:=point(rows[-1].points[0]).lerp(point(rows[-1].points[1]),.5)
	var result:=Router.new().solve(a,b,[rows])
	print(path," length ",result.get("length",result.get("error")))
	check("length" in result,"disconnected "+path[1])
	check("error" in Router.new().solve(b,a,[rows]),"wrong way "+path[1])
	for i in range(1,rows.size()-1):
		var r:Dictionary=rows[i]
		for upper_id in AREAS[at][1]:
			var upper:Dictionary=d.roads.by_id[upper_id]
			var approach:=point(r.points[0]).lerp(point(r.points[1]),.25)
			var across:=point(upper.points[-2]).lerp(point(upper.points[-1]),.75)
			if upper.tags.get("access")=="no":
				# An excluded destination can snap back to the lower ramp.
				# Test it alone, then allow the isolated upper fixture to
				# check that the crossing still does not create a junction.
				check("error" in Router.new().solve(approach,across,[[upper]]),"allowed closed service")
				upper=upper.duplicate(true)
				upper.tags.erase("access")
			var false_turn:=Router.new().solve(approach,across,[[r,upper]])
			check("error" in false_turn,"joined different decks "+r.id+" "+upper_id)
		var prior:=r.duplicate(true)
		prior.erase("covered")
		var entries:=rows.duplicate()
		entries[i]=prior
		check("error" in Router.new().solve(a,b,[entries]),"allowed unresolved "+r.id)
		for field in ["access","motor_vehicle","motorcar"]:
			var restricted:=r.duplicate(true)
			restricted.tags[field]="private"
			entries[i]=restricted
			check("error" in Router.new().solve(a,b,[entries]),"allowed private "+field+" "+r.id)
		for shift in [-.77,0.,.77]:
			for lane in int(r.lanes):
				var width:float=r.width/r.lanes
				scan(d,at,r,width*(lane+.5)-r.width*.5+shift,true)

func run():
	if not OS.get_environment("XDG_DATA_HOME"): quit(2);return
	var d=District.new(false,true)
	root.add_child(d)
	for at in AREAS:
		d.focus(at,true)
		d.position=-Vector3(at.x,0.,at.y)
		for i in 3: await physics_frame
		for group in AREAS[at][0]:
			var ready:=true
			for id in group:
				if not d.roads.by_id.has(id): ready=false
			check(ready,"missing chain "+str(group))
			if ready: route(d,at,group)
		for id in AREAS[at][1]:
			check(d.roads.by_id.has(id),"missing upper "+id)
			if not d.roads.by_id.has(id): continue
			var r:Dictionary=d.roads.by_id[id]
			for lane in int(r.lanes):
				var center:float=r.width*((lane+.5)/r.lanes-.5)
				for offset in [-.77,.77]: scan(d,at,r,center+offset,false)
		print(at," samples ",samples," walls ",wall_hits," failures ",failures)
	check(d.stream.attempts==0,"network")
	d.free()
	quit(int(failures>0))
