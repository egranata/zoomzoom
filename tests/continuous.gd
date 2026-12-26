extends "jackpot.gd"

# Reuse the normal place and GPS flow. Override the short crossing probe to
# follow the entire road from the initial spawn using only keyboard commands.

func _initialize():
	args.append("--drive")
	run.call_deferred()

func crossing():
	var path:PackedVector2Array = gps.route.points
	var car=game.car
	# Skip camera, model and map drawing. Physics, streaming, GPS and
	# odometer updates stay live in the accelerated headless run.
	if DisplayServer.get_name()=="headless":
		game.set_process(false)
		game.street_map.hide()
	# Bound cornering acceleration to about 3.8 m/s², then propagate the
	# braking envelope back through the route assuming 3.5 m/s² deceleration.
	var speeds:=[]
	for j in path.size():
		var speed:=29.
		if j>0 and j<path.size()-1:
			var a:=path[j]-path[j-1]
			var b:=path[j+1]-path[j]
			var angle:=absf(a.angle_to(b))
			if angle>.015: speed=clampf(sqrt(3.8*maxf(9.,minf(a.length(),b.length()))/angle),5.,29.)
		speeds.append(speed)
	speeds[-1]=4.
	for j in range(path.size()-2,-1,-1):
		speeds[j]=minf(speeds[j],sqrt(pow(speeds[j+1],2)+7.*path[j].distance_to(path[j+1])))
	var cur:=1
	var last:=0
	var dirt:=0
	var surface:=""
	var air:=0
	var peak:=0.
	var prev:Vector3=car.map_position
	var worst:=0.
	var step:=0.
	var holds:=0
	var shifts:=0
	var frame:Vector3=car.map_origin
	var start:=Time.get_ticks_msec()
	for tick in 900000:
		await physics_frame
		if paused:
			holds+=1
			if not game.blocked_at.is_finite(): return fail("Unexpected pause")
			var deadline:=Time.get_ticks_msec()+15000
			while not game.district.available(game.blocked_at):
				await process_frame
				if Time.get_ticks_msec()>deadline: return fail("Blocked "+str(game.blocked_at)+" "+gen.failure)
			if not game.retry_scenery(): return fail("Retry failed")
			paused=false
		var point:Vector3=car.map_position
		var p:=Vector2(point.x,point.z)
		var speed:float=car.speed_mps
		step=maxf(step,prev.distance_to(point))
		prev=point
		peak=maxf(peak,speed)
		if frame!=car.map_origin:
			shifts+=1
			frame=car.map_origin
		while cur<path.size()-1 and (path[cur]-p).dot(path[cur]-path[cur-1])<0:
			cur+=1
			last=tick
		var near:=Geometry2D.get_closest_point_to_segment(p,path[cur-1],path[cur])
		var dist:=near.distance_to(p)
		worst=maxf(dist,worst)
		if surface!=car.surface:
			surface=car.surface
			print("Contact ",surface," at ",point," node ",cur," tick ",tick)
		if car.surface=="dirt":dirt+=1
		if car.surface=="air":air+=1
		if tick%2000==0: print(tick," p ",point," node ",cur," v ",speed," lateral ",dist," dirt ",dirt," air ",air," holds ",holds," ms ",Time.get_ticks_msec()-start," trip ",game.street_map.trip_metres," memory ",OS.get_static_memory_usage())
		# The longest straight is 5.58 km, over 8,000 ticks at cruise.
		if step>1.25 or car.reset_pending or game.edge_notice_until>game.ticks or dist>18 or tick-last>18000 or gen.attempts or game.district.stream.attempts:
			return fail("Interrupted "+str([tick,point,cur,speed,step,dist,car.surface,car.reset_pending,gen.attempts,game.district.stream.attempts]))
		if not gps.route:
			if p.distance_to(path[-1])>16 or not "Arrived" in gps.guidance.text: return fail("GPS lost")
			print("PASS arrival ",[tick,point,cur,peak,step,worst,dirt,air,shifts,holds,game.street_map.trip_metres,gen.attempts,game.district.stream.attempts,gps.reroutes])
			quit()
			return
		# Pure pursuit with a 2.66 m wheelbase. Aim along the next bends,
		# then tap the steering key that brings us toward the desired angle.
		var look:=maxf(5.,speed*.72)
		var target:=near
		var index:=cur
		while index<path.size()-1 and target.distance_to(path[index])<look:
			look-=target.distance_to(path[index])
			target=path[index]
			index+=1
		target=target.move_toward(path[index],look)
		var dir:=-Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var delta:=target-p
		var steer:float=-atan(5.32*dir.cross(delta)/maxf(1,delta.length_squared()))-car.steer
		var goal:=minf(29.,sqrt(pow(speeds[cur],2)+7.*near.distance_to(path[cur])))
		game.pressed=("W" if speed<goal else "S" if speed>goal+.6 else "")+("A" if steer>.001 else "D" if steer<-.001 else "")
	fail("No arrival")
