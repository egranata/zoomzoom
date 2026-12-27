extends Node3D

const Lanes = preload("res://traffic/lanes.gd")
const Auto = preload("res://traffic/vehicle.gd")
const ACTIVE := 450.
const BUFFER := 7.
const STEP := .1
var graph = Lanes.new()
var cars:Array[Auto] = []
var walkers
var game
var pace := 1.
var grip := 1.
var caution := 0.

func adapt(wet:float,rain:float,dark:float):
	grip = 1.-.32*wet
	caution = clampf(.42*wet+.38*rain+.2*dark,0.,1.)
	pace = 1.-.29*caution

var density := 1.:
	set(value):
		density = clampf(value,0.,1.5)
		if density==0.:
			clear()
			initial = false
var center := Vector2.INF
var dirty := true
var player := Vector2.ZERO
var heading := Vector2.UP
var clock := 0.
var spawn_timer := 0.
var serial := 0
var decision := 0.
var seed_value := 52391
var initial := true
var spawns := []
var retired := 0

func setup(owner_game):
	game = owner_game
	graph.rng.seed = seed_value
	game.district.roads_added.connect(invalidate)
	game.district.roads_removed.connect(invalidate)

func invalidate(_id:String,_ways:=[]):
	dirty = true

func clear():
	for c in cars: c.free()
	cars.clear()
	spawns.clear()
	dirty = true
	initial = true
	spawn_timer = 0.
	decision = 0.

func road_height(p:Vector2,e:Dictionary) -> float:
	if e.way:
		return game.district.roads.deck_height(p,e.way)
	return game.generator().elevation(p.x,p.y)

func available(p:Vector2,e:Dictionary) -> bool:
	if e.way:
		return game.district.roads.loaded.has(e.way)
	return game.generator().available(p)

func rebuild():
	dirty = false
	center = player
	graph.build(game,center)
	spawns.clear()
	for e in graph.edges:
		if e.finish-e.start<19.: continue
		var path:Curve2D = e.path
		var near := path.get_closest_offset(center)
		var lo := maxf(e.start+3.,near-ACTIVE)
		var hi := minf(e.finish-12.,near+ACTIVE)
		if hi<=lo: continue
		# Weight sources by usable road length and by arterial capacity.
		var spacing := 60. if e.kind in ["motorway","trunk","primary","secondary"] else 140.
		var n := clampi(ceili((hi-lo)/spacing),1,12)
		for k in n:
			var s := lerpf(lo,hi,(k+.5)/n)
			var p := path.sample_baked(s)
			if center.distance_to(p)>ACTIVE: continue
			for lane in e.count:
				spawns.append([e,lane,s])

func on_screen(at:Vector3) -> bool:
	return game.camera.is_position_in_frustum(to_global(at))

func unoccupied(at:Vector3,gap:float,skip:Auto=null) -> bool:
	if at.distance_to(game.car.map_position)<gap: return false
	for other in cars:
		if other!=skip and at.distance_to(other.at)<gap: return false
	return true

func extend(c:Auto):
	var look := -c.s
	for leg in c.plans: look += leg.length
	while look<maxf(65.,c.speed*4.5/grip) and c.plans.size()<16:
		var link:Dictionary = c.plans[-1].link
		if not link: break
		var leg:Dictionary = graph.plan(link.edge,link.lane)
		c.plans.append(leg)
		look += leg.length

func spawn(e:Dictionary,lane:int,station:float,hidden:bool) -> Auto:
	var p := Lanes.way_point(e,station,lane)
	if not available(p,e): return null
	if p.distance_to(player)<(72. if hidden else 29.) or p.distance_to(player)>ACTIVE: return null
	var at := Vector3(p.x,road_height(p,e)+.55,p.y)
	if hidden and p.distance_to(player)<345. and on_screen(at): return null
	if not unoccupied(at,clampf(e.limit*(1.4+caution*.35),15.,48.)): return null
	var first:Dictionary = graph.plan(e,lane)
	if not first.link and first.join<station+ACTIVE: return null
	var s:float = first.line.get_closest_offset(p)
	if s>first.bar-4.: return null
	var c := Auto.new()
	c.s = s
	c.plans.append(first)
	c.desire = graph.rng.randf_range(.81,1.)
	c.speed = minf(e.limit*c.desire*pace,sqrt(maxf(0.,6.*grip*(first.bar-s))))
	extend(c)
	c.forward = c.sample(-.75).direction_to(c.sample(.75))
	if c.forward==Vector2.ZERO or (walkers and walkers.yield_distance(at,c.forward,15.)<INF):
		c.free()
		return null
	serial += 1
	c.at = at
	c.setup(serial)
	c.model.body.visibility_range_end = 330.
	c.model.body.visibility_range_end_margin = 24.
	c.model.body.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	c.place()
	add_child(c)
	cars.append(c)
	return c

# Before the first rendered frame, seed the road the driver is looking
# down. Subsequent arrivals always start behind the camera or beyond LOD.
func nearby(target:int):
	var sources := []
	for e in graph.edges:
		if e.finish-e.start<20.: continue
		var path:Curve2D = e.path
		var station := clampf(path.get_closest_offset(player+heading*52.),e.start+2.,e.finish-10.)
		var p := path.sample_baked(station)
		var offset := p-player
		if offset.dot(heading)<28. or offset.length()>115. or absf(offset.cross(heading))>22.: continue
		if absf(heading.dot(path.sample_baked(station).direction_to(path.sample_baked(station+1.))))<.82: continue
		sources.append([offset.distance_to(heading*52.),e,station])
	sources.sort_custom(func(a,b):return a[0]<b[0])
	for item in sources:
		var e:Dictionary = item[1]
		for k in e.count:
			if cars.size()>=target: return
			var lane:int = e.count-k-1
			for shift in [0.,38.,-38.,72.,-72.]:
				var station:float = item[2]+shift
				if station<e.start+2. or station>e.finish-10.: continue
				var offset:Vector2 = e.path.sample_baked(station)-player
				if offset.dot(heading)<28.: continue
				if spawn(e,lane,station,false): break

func populate():
	if not spawns: return
	var target := mini(roundi(19.*density),spawns.size())
	if initial: nearby(mini(4,target))
	var attempts := 100 if initial else 9
	for i in attempts:
		if cars.size()>=target: break
		var item:Array = spawns[graph.rng.randi_range(0,spawns.size()-1)]
		var e:Dictionary = item[0]
		var station := clampf(item[2]+graph.rng.randf_range(-23.,23.),e.start+2.,e.finish-8.)
		spawn(e,item[1],station,not initial)
	initial = false

# Stop-line distance is measured along the planned path, including short
# approach fragments and across shape nodes. A merge is a yield, not a stop.
func inspect(c:Auto):
	extend(c)
	c.control = {}
	c.distance = INF
	c.direction = 0
	c.target = c.edge.limit*c.desire*pace
	var pos := -c.s
	for leg in c.plans:
		var d:float = pos+leg.bar
		if not leg.link:
			c.target = minf(c.target,sqrt(maxf(0.,6.*grip*d)))
			break
		if leg.turn!="through" or leg.merge:
			if d<38. and c.direction==0: c.direction = -1 if leg.turn=="left" or leg.merge else 1
			var turn_speed := (6. if leg.turn!="through" else 19.)*pace
			c.target = minf(c.target,sqrt(turn_speed*turn_speed+6.*grip*maxf(0.,d)))
		if leg.governed and not leg.admitted and not c.control:
			c.control = leg
			c.distance = d
			if d<4. and leg.arrived==INF: leg.arrived = clock
		pos += leg.length
		c.target = minf(c.target,sqrt((leg.link.edge.limit*pace)**2+6.*grip*maxf(0.,pos)))
	if c.change_end>c.s: c.direction = -1 if c.change>0. else 1

func green(leg:Dictionary) -> bool:
	if not leg.edge.signal: return true
	var lights = game.district.roads
	return lights.signal_state(lights.elapsed,leg.edge.group)=="green"

func blocked_exit(c:Auto,leg:Dictionary) -> bool:
	var exit:Vector2 = leg.goal
	var axis:Vector2 = leg.link.edge.first
	var tail := exit+axis*6.
	if absf(game.car.map_position.y-c.at.y)<3. and player.distance_to(Geometry2D.get_closest_point_to_segment(player,exit,tail))<3.5: return true
	for other in cars:
		if c==other or absf(other.at.y-c.at.y)>3.: continue
		var p := other.point()
		if other.speed>=3.: continue
		var foot := Geometry2D.get_closest_point_to_segment(p,exit,tail)
		if overlap(foot,axis,p,other.forward): return true
	return false

func can_enter(c:Auto,leg:Dictionary) -> bool:
	if blocked_exit(c,leg): return false
	var e:Dictionary = leg.edge
	for other in cars:
		if other==c or absf(other.at.y-c.at.y)>5.: continue
		# A merging car waits for a time gap on the receiving lane. Never
		# stop free-flow traffic just because a slip road touches its node.
		if leg.merge and other.edge.kind==leg.link.edge.kind:
			var approach:Vector2 = leg.goal-other.point()
			if absf(approach.cross(other.forward))<4. and approach.dot(other.forward)>-8. and approach.length()<maxf(12.,other.speed*(2.4+.85*caution)): return false
		for crossing in other.plans:
			if crossing.admitted and is_same(crossing.edge.v,e.v):
				if leg.turn=="through" and crossing.turn=="through" and absf(e.last.dot(crossing.edge.last))>.93 and crossing.goal.distance_to(leg.goal)>2.7: continue
				return false
		if not other.control or not is_same(other.control.edge.v,e.v) or not green(other.control): continue
		var rival := other.control
		if rival.turn=="through" and leg.turn=="left" and e.last.dot(rival.edge.last)<-.7 and other.distance<maxf(8.,other.speed*(3.5+caution)): return false
		if not e.signal:
			if e.stop and not rival.edge.stop and other.distance<maxf(7.,other.speed*2.8): return false
			if rival.edge.stop==e.stop and rival.arrived<leg.arrived and not other.blocked: return false
	return true

func control(c:Auto,dt:float):
	var leg := c.control
	if not leg: return
	var d := c.distance
	var e:Dictionary = leg.edge
	var go := green(leg)
	if e.stop and go:
		if d<.5 and c.speed<.15: leg.dwell += dt
		go = leg.dwell>=1.
	var threshold := maxf(3.,c.speed*.25) if e.signal or e.stop else maxf(6.,c.speed*.95)
	if go and d<=threshold:
		go = can_enter(c,leg)
		if go:
			leg.admitted = true
			c.blocked = 0.
			return
		c.blocked += dt
	if not go or d>threshold:
		var inner := 0. if not go else (minf(12.,c.target) if not e.stop else 0.)
		c.target = minf(c.target,sqrt(maxf(0.,inner*inner+6.*grip*(d-.12))))
		if not go:
			c.state = "signal" if not green(leg) else ("stop" if e.stop else "yield")

func pass_slow(c:Auto) -> bool:
	var e:Dictionary = c.edge
	if c.change_end>c.s or c.plans[0].join-c.s<maxf(55.,c.speed*4.): return false
	if not e.kind in ["motorway","trunk","primary"] or e.tags.get("overtaking") in ["no","no_forward","no_backward"]: return false
	var marks := str(e.tags.get("change:lanes:"+e.direction,e.tags.get("change:lanes",""))).split("|")
	var next := c.lane-1
	if c.speed<2. and c.lane+1<e.count and (next<0 or (e.turns.size()==e.count and "through" not in e.turns[next])):
		next = c.lane+1
	if next<0: return false
	if marks.size()==e.count:
		var forbidden := ["no","not_left","only_right"] if next<c.lane else ["no","not_right","only_left"]
		if marks[c.lane] in forbidden: return false
	if e.turns.size()==e.count and "through" not in e.turns[next]: return false
	var shift:float = (c.lane-next)*e.width
	var p := c.point()+c.forward.orthogonal()*shift
	for other in cars:
		if other==c or absf(other.at.y-c.at.y)>3.: continue
		var gap := other.point()-p
		if absf(gap.cross(c.forward))<2.5 and absf(gap.dot(c.forward))<maxf(14.,maxf(other.speed,c.speed)*(2.+caution)): return false
	var gap := player-p
	if absf(gap.cross(c.forward))<2.7 and absf(gap.dot(c.forward))<maxf(20.,game.car.linear_velocity.length()*2.): return false
	var plan:Dictionary = graph.plan(e,next)
	if plan.turn!="through": return false
	c.s = plan.line.get_closest_offset(p)
	c.change = shift
	c.change_start = c.s
	c.change_end = c.s+maxf(7.,c.speed*2.5)
	c.plans = [plan]
	c.passed = true
	extend(c)
	return true

func follow(c:Auto):
	var p := c.point()
	var gap := INF
	var leader := 0.
	for other in cars:
		if other==c or absf(c.at.y-other.at.y)>3.: continue
		var rel := other.point()-p
		var ahead := rel.dot(c.forward)
		if ahead<=0. or ahead>=gap or absf(rel.cross(c.forward))>2.15: continue
		if other.forward.dot(c.forward)<.45: continue
		gap = ahead
		leader = maxf(0.,other.speed*c.forward.dot(other.forward))
	var delta := player-p
	var front := delta.dot(c.forward)
	if absf(game.car.map_position.y-c.at.y)<3. and front>0. and front<gap:
		var velocity:Vector3 = game.car.linear_velocity
		var relative := Vector2(velocity.x,velocity.z)
		var crossing := delta+relative*clampf(front/maxf(1.,c.speed-relative.dot(c.forward)),0.,1.3)
		if absf(delta.cross(c.forward))<2.3 or absf(crossing.cross(c.forward))<2.7:
			gap = front-(3. if relative.length()<1. else 0.)
			leader = maxf(0.,relative.dot(c.forward))
	if gap<INF:
		# Leave extra reaction time while moving. Retain ordinary queue spacing.
		var free := gap-BUFFER-minf(c.speed,leader)*.72*caution
		var cap := minf(sqrt(maxf(0.,leader*leader+7.*grip*free)),maxf(0.,leader*.35+free*.65))
		if cap<c.target:
			if c.speed>leader+1.5 or leader<1.: c.slow += STEP
			if c.slow>1.2 and gap>6.5 and pass_slow(c):
				c.slow = 0.
				c.state = "passing"
			elif c.change_end>c.s and c.speed<3.:
				c.target = minf(c.target,2.5)
			else:
				c.target = cap
				c.state = "following"
	else: c.slow = 0.
	if walkers:
		var distance:float = walkers.yield_distance(c.at,c.forward,maxf(24.,c.speed*c.speed/(6.*grip)+8.))
		if distance<INF:
			c.target = minf(c.target,sqrt(maxf(0.,6.*grip*(distance-4.5))))
			c.state = "crosswalk"

# Reject a prospective pose if its chassis would overlap a neighbor. This
# is a last guard for cut-ins, tight bends and abrupt downstream stops.
static func overlap(a:Vector2,f:Vector2,b:Vector2,g:Vector2) -> bool:
	var delta := a-b
	if delta.length_squared()>25.: return false
	var dot := absf(f.dot(g))
	var cross := absf(f.cross(g))
	var along := 2.24*(1.+dot)+.96*cross
	var across := .96*(1.+dot)+2.24*cross
	return absf(delta.dot(f))<along and absf(delta.dot(g))<along and absf(delta.cross(f))<across and absf(delta.cross(g))<across

func recover(c:Auto,delta:float):
	c.wait += delta
	if c.damage>=1.:
		c.state = "disabled"
		if c.wait>=12. and not on_screen(c.at): c.retirement = true
		return
	if c.crash>delta:
		c.crash -= delta
		return
	if not unoccupied(c.last_road,6.,c) or not unoccupied(c.at,5.,c): return
	c.returning = true
	c.at = c.at.move_toward(c.last_road,delta*2.)
	if c.at==c.last_road:
		c.returning = false
		c.crash = 0.
		c.wait = 0.
		c.direction = 0
		c.state = "drive"

func move_car(c:Auto,delta:float):
	var step := c.speed*delta
	if c.control and not c.control.admitted and c.state in ["signal","stop","yield","following"]:
		step = minf(step,maxf(0.,c.distance))
	if step<=0.: return
	var p := c.sample(step)
	var axis := c.sample(step-.85).direction_to(c.sample(step+.85))
	if not available(p,c.edge) or axis==Vector2.ZERO:
		c.speed = 0.
		return
	for other in cars:
		if c!=other and absf(c.at.y-other.at.y)<2. and overlap(p,axis,other.point(),other.forward):
			c.speed = 0.
			c.state = "yield"
			return
	c.s += step
	c.distance -= step
	while c.s>=c.plans[0].length:
		c.s -= c.plans[0].length
		if c.plans.size()==1:
			c.retirement = true
			return
		c.plans.pop_front()
		c.change_end = 0.
		c.change = 0.
	var y := road_height(p,c.edge)+.55
	if absf(y-c.at.y)>1.8:
		c.retirement = true
		return
	var pitch := atan2(y-c.at.y,step)
	c.grade = lerpf(c.grade,clampf(pitch,-.22,.22),minf(1.,step*.3))
	c.at = Vector3(p.x,y,p.y)
	c.forward = axis

func tick(delta:float):
	if density<=0.: return
	var at:Vector3 = game.car.map_position
	player = Vector2(at.x,at.z)
	heading = -Vector2(game.car.basis.z.x,game.car.basis.z.z)
	clock += delta
	if dirty or center.distance_squared_to(player)>140.*140.: rebuild()
	spawn_timer -= delta
	if spawn_timer<=0.:
		populate()
		spawn_timer = .45
	decision -= delta
	if decision<=.00001:
		decision = STEP
		for c in cars:
			if c.crash>0.: continue
			c.state = "drive"
			inspect(c)
		for c in cars:
			if c.crash>0.: continue
			control(c,STEP)
			follow(c)
	for i in range(cars.size()-1,-1,-1):
		var c := cars[i]
		var distance := c.at.distance_to(at)
		if distance>ACTIVE+120. or not available(c.point(),c.edge) or c.retirement or (
				(distance>ACTIVE or c.wait>65. or cars.size()>roundi(density*19.)) and distance>25. and not on_screen(c.at)):
			cars.remove_at(i)
			c.free()
			retired += 1
			continue
		c.collision_layer = 2 if distance<55. else 0
		if c.crash>0.: recover(c,delta)
		else:
			c.braking = c.speed>c.target+.2 or c.speed<.2
			c.speed = move_toward(c.speed,c.target*(1.-.55*c.damage),(7.*grip if c.braking else 2.7*pace)*delta)
			move_car(c,delta)
			c.wait = c.wait+delta if c.speed<.15 else 0.
			if c.wait>45. and c.state!="signal":
				c.slow = 5.
				if not c.control or not c.control.edge.signal:
					if not pass_slow(c) and c.wait>90.: c.retirement = true
		c.model.sync(c.speed,c.braking,c.direction,delta)
