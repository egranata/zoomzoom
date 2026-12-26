extends SceneTree

# Measure the traffic from world poses, independently of its graph and state flags.
# Real Brooks stop bars are painted 20.6 metres upstream of the centre.
const Geo=preload("res://places/geo.gd")
const MERGE=Vector2(-2651.846,-135.515)
const SPOKES=[Vector2(-53.5,27.414),Vector2(67.217,-34.373),Vector2(-4.097,-182.337),Vector2(.626,32.517)]
var game
var errors:={}
var prev:={}
var stopped:={}
var works:={}
var counters:={}
var pairs:={}
var longest:=0.
var phase:=0.
var elko:=false
var seen:={}
var peak:=0
var queued:=0
var discharged:=0
var ramp:={}
var gates:={}

func count(key):
	counters[key]=counters.get(key,0)+1

func check(ok:bool,key:String,info=""):
	if ok: return
	errors[key]=errors.get(key,0)+1
	if errors[key]<4: printerr("FAIL ",key," @",snappedf(phase,.01)," ",info)

func _initialize(): run.call_deferred()

func run():
	seed(5713524)
	var args:=OS.get_cmdline_user_args()
	elko="--merge" in args
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=3 if "--heavy" in args else 2
	game.menu.options.pedestrians="--walk" in args
	game.menu.start_place(Geo.unproject(Geo.region(100).origin,MERGE) if elko else Geo.places()[18])
	if game.live or not game.running:
		printerr("Missing installed data")
		quit(1)
		return
	var paint=game.district.roads
	if elko:
		for key in ["14318160","44553486","704700830"]:
			check(paint.by_id.has(key),"missing ramp",key)
	# Park off the lane to allow uninterrupted service. Keep normal streaming.
	var p:=MERGE+Vector2(-90,-100) if elko else Vector2(70,75)
	game.car.recover_at(Transform3D(Basis.IDENTITY,Vector3(p.x,game.district.elevation(p.x,p.y)+.6,p.y)))
	for i in 24: await physics_frame
	game.car.freeze=true
	var traffic=game.traffic
	var dt:=1./15.
	var duration:=1800. if "--long" in args else 180.
	var begin:=Time.get_ticks_msec()
	for step in int(duration/dt):
		if "--normal" in args:
			for j in 4: await physics_frame
		else:
			paint.elapsed+=dt
			if "--walk" in args: game.pedestrians.tick(dt)
			traffic.tick(dt)
		phase=paint.elapsed
		check(paint.signal_state(phase,true)!="green" or paint.signal_state(phase,false)!="green","both green")
		frame(traffic.cars,dt)
		if step>0 and step%4500==0: print("Elapsed ",phase," ",counters," errors ",errors)
	check(seen.size()>=4,"no population",seen.size())
	if elko:
		check(counters.get("ramp",0)>0,"no completed ramp approaches")
		check(counters.get("through",0)>0,"no through traffic")
	else:
		check(counters.get("entries",0)>0,"no junction flow")
		check(stopped.size()>0 and discharged>0,"no red to green discharge")
		if duration>300:
			for a in 4: check(counters.get(a,0)>0,"unserved approach",a)
			check(queued>1,"no queue")
	print("Flow ",duration,"s cars ",seen.size()," peak ",peak," entries ",counters," stopped ",stopped.size()," discharged ",discharged," queue ",queued," max standstill ",longest," wall seconds ",(Time.get_ticks_msec()-begin)*.001," failures ",errors)
	quit(int(not errors.is_empty()))

func frame(cars:Array,dt:float):
	peak=maxi(peak,cars.size())
	var now:={}
	var q:=[0,0,0,0]
	for c in cars:
		var p:=Vector2(c.at.x,c.at.z)
		var id:int=c.id
		var f:Vector2=c.forward
		var born:=not prev.has(id)
		check(not now.has(id),"duplicate active ID",id)
		check(c.at.is_finite() and f.is_finite() and is_finite(c.speed),"nonfinite pose",id)
		if born:
			seen[id]=true
			check(c.at.distance_to(game.car.map_position)>4.,"player spawn overlap",c.at)
		if not born and c.speed<.2 and c.at.distance_to(prev[id].at)<.1:
			if not works.has(id): works[id]=phase
			longest=maxf(longest,phase-works[id])
			if phase-works[id]>=103 and phase-works[id]<103+dt:
				check(false,"two whole cycles without movement",[id,c.at,c.state])
		else: works.erase(id)
		for t in now:
			var other:Dictionary=now[t]
			if c.at.distance_squared_to(other.at)>22. or absf(c.at.y-other.at.y)>1.4: continue
			var key:=Vector2i(mini(id,t),maxi(id,t))
			if pairs.has(key): continue
			if intersect(p,f,other.p,other.f):
				pairs[key]=true
				check(false,"spawn overlap" if born or other.born else "AI overlap",[id,p,f,c.speed,c.state,t,other.p,other.f,other.speed])
		now[id]={"at":c.at,"p":p,"f":f,"speed":c.speed,"born":born}
		if born: continue
		if elko:
			merge(id,p,f)
			continue
		if p.length_squared()>2500: continue
		for i in 4:
			var axis:Vector2=SPOKES[i].normalized()
			if axis.dot(f)>-.85 or absf(axis.cross(p))>11.: continue
			var m:=p.dot(axis)
			if m<20 or m>49: continue
			var cycle:=fposmod(phase+(0 if i<2 else 25),50)
			if c.speed<.2 and cycle>=23:
				q[i]+=1
				stopped[id]=i
			# Nose moving through the line on settled red. Allow a
			# 0.4 m tolerance for slightly different car lengths.
			if m<22.2 and prev[id].p.dot(axis)>=22.2:
				if cycle>=23.5: check(false,"red entry",[i,id,m,c.speed,cycle])
				count("entries")
				count(i)
				if stopped.get(id)==i:
					discharged+=1
					stopped[id]=-1
	for n in q: queued=maxi(queued,n)
	prev=now

func intersect(p:Vector2,f:Vector2,b:Vector2,h:Vector2)->bool:
	# Strict interior of two compact cars (3.8 m by 1.6 m).
	for axis in [f,f.orthogonal(),h,h.orthogonal()]:
		var radius:=1.9*(absf(f.dot(axis))+absf(h.dot(axis)))+.8*(absf(f.cross(axis))+absf(h.cross(axis)))
		if absf((b-p).dot(axis))>=radius: return false
	return true

func merge(id:int,p:Vector2,f:Vector2):
	var road:Vector2=MERGE-Vector2(-2600.503,-185.743)
	var axis:=road.normalized()
	var relative:=p-MERGE
	if f.dot(axis)<.93: return
	var s:=relative.dot(axis)
	var across:=relative.dot(-axis.orthogonal())
	if s>=-112 and s<=-98:
		ramp[id]=across
	if s>17 and s<40 and ramp.has(id) and not gates.has(id):
		gates[id]=true
		var incoming:float=ramp[id]
		if counters.get("samples",0)<8: print("Merge sample ",id," from ",incoming," to ",across)
		count("samples")
		count("ramp" if incoming> -5. else "through")
