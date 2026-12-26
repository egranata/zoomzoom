extends Node3D

# One bounded walk on each side of a marked crossing. The same person can
# return the other way. Sidewalk-only walks never step into a traffic lane.
const Model = preload("res://traffic/pedestrians_model.gd")
const RADIUS := 175.
const WALK_SPEED := 1.48
const BODY_MARGIN := 1.44
class Walker:
	var at:Vector3
	var p:Vector2
	var phase := "walking"
	var center:Vector2
	var cross:Vector2
	var half:float
	var marked := false
	var group := false
	var signalized := false
	var live := false
	var way := ""
	var side := 1.
	var length := 12.
	var outbound := false
	var speed := 1.38
	var hold := 0.
	var retreat := Vector2.ZERO
	var model:Node3D
	var posts:Array[Node3D] = []
	var icons:Array[MeshInstance3D] = []
	func curb() -> Vector2: return center+cross*side*(half+.81)
	func end() -> Vector2: return curb()+cross.orthogonal()*length

var game
var roads
var enabled := true
var walkers:Array[Walker] = []
var wardrobe := {}
var lenses := {}
var anchor := Vector2.INF
var next_scan := 0.
var dirty := false
var population := 0

func setup(owner_game):
	game = owner_game
	roads = null if game.live else game.district.roads
	game.district.roads_added.connect(changed)
	game.district.roads_removed.connect(changed)
	for light in [false,true]: lenses[light] = Model.sign(light)

func changed(_id,_ways=null):
	dirty = true

func remove(w:Walker):
	w.model.free()
	for post in w.posts: post.free()
	walkers.erase(w)

func clear():
	for w in walkers.duplicate(): remove(w)
	anchor = Vector2.INF
	next_scan = 0.

func ground(w:Walker,p:Vector2) -> Vector3:
	var y:float
	if w.live:
		y = game.generator().elevation(p.x,p.y)+.115
	else:
		y = roads.deck_height(p,w.way)
		y += lerpf(.026,.087,smoothstep(w.half-.05,w.half+.18,absf((p-w.center).dot(w.cross))))
	return Vector3(p.x,y,p.y)

func signs(w:Walker):
	for side in [-1.,1.]:
		var root := Node3D.new()
		add_child(root)
		w.posts.append(root)
		root.position = ground(w,w.center+w.cross*side*(w.half+1.3)-w.cross.orthogonal()*1.24)
		root.basis = Basis.looking_at(Vector3(side*w.cross.x,0,side*w.cross.y))
		var pole := CylinderMesh.new()
		pole.radial_segments = 10
		pole.top_radius = .045
		pole.bottom_radius = .065
		pole.height = 2.31
		var box := BoxMesh.new()
		box.size = Vector3(.426,.497,.144)
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color("303639")
		pole.material = grey
		box.material = grey
		Model.part(root,pole,Vector3.UP*1.15)
		var head := Model.part(root,box,Vector3.UP*2.1)
		w.icons.append(Model.part(head,lenses[false],Vector3.ZERO))

func walk_open(w:Walker) -> bool:
	if not w.marked: return false
	if not w.signalized: return true
	# Road lamps give the parallel direction a 20 second green, then
	# yellow and all-red. Reserve clearance time for the complete walk.
	var remaining := (w.half+.81)*2./WALK_SPEED
	var elapsed:float = roads.elapsed
	return roads.signal_state(elapsed,not w.group)=="green" and roads.signal_state(elapsed+remaining,w.group)=="red"

func yield_distance(at:Vector3,forward:Vector2,lookahead:float) -> float:
	var nearest := INF
	for w in walkers:
		if not w.marked or absf(at.y-w.at.y) > 2.6: continue
		var clearing := w.phase=="evading" and w.model.visible and absf((w.p-w.center).dot(w.cross))<w.half+.35
		if not clearing and w.phase!="crossing" and not (w.phase=="waiting" and walk_open(w)): continue
		var delta := w.center-Vector2(at.x,at.z)
		var along := delta.dot(forward)
		if along<0 or along>lookahead: continue
		if absf(forward.dot(w.cross))>.62 or absf(forward.cross(delta))>w.half+.45: continue
		nearest = minf(nearest,along)
	return nearest

# A turning car may be approaching from outside the crossing's road.
# Project to the two curb endpoints as well as the current pedestrian.
func path_free(w:Walker,at:Vector3,dir:Vector2,speed:float) -> bool:
	if absf(at.y-w.at.y)>2.6: return true
	var p := Vector2(at.x,at.z)
	var line := w.cross*w.half
	var a := w.center-line
	var b := w.center+line
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b))<3.2: return false
	var future := p+dir*(maxf(.0,speed)*2.1+2.7)
	var pair := Geometry2D.get_closest_points_between_segments(p,future,a,b)
	return pair[0].distance_to(pair[1])>BODY_MARGIN

func safe_entry(w:Walker) -> bool:
	var velocity := Vector2(game.car.linear_velocity.x,game.car.linear_velocity.z)
	var axis := -Vector2(game.car.basis.z.x,game.car.basis.z.z)
	if not path_free(w,game.car.map_position,velocity.normalized() if velocity.length()>.25 else axis,velocity.length()): return false
	for vehicle in game.traffic.cars:
		if not path_free(w,vehicle.at,vehicle.forward,vehicle.speed): return false
	return true

func threat(w:Walker,at:Vector3,dir:Vector2,speed:float) -> bool:
	if absf(at.y-w.at.y)>2.6: return false
	var delta := w.p-Vector2(at.x,at.z)
	var along := delta.dot(dir)
	return absf(delta.cross(dir))<BODY_MARGIN and along>=-2.62 and along<=2.68+speed*.7

func endangered(w:Walker,predict:=true) -> bool:
	var velocity := Vector2(game.car.linear_velocity.x,game.car.linear_velocity.z)
	var axis := -Vector2(game.car.basis.z.x,game.car.basis.z.z).normalized()
	if threat(w,game.car.map_position,axis,0.): return true
	if predict and velocity.length()>.25 and threat(w,game.car.map_position,velocity.normalized(),velocity.length()): return true
	for vehicle in game.traffic.cars:
		if threat(w,vehicle.at,vehicle.forward,vehicle.speed if predict else 0.): return true
	return false

# No pedestrian collision bodies. Move to the nearest clear sidewalk if a
# vehicle encroaches, even for a teleport or a very late player turn. If
# both retreats are occupied the person stays out of sight until clear.
func evade(w:Walker):
	var previous := w.p
	var urgent := not w.model.visible or endangered(w,false)
	w.phase = "evading"
	w.hold = 1.7
	w.outbound = true
	w.side = 1. if (w.p-w.center).dot(w.cross)>0 else -1.
	var along := (previous-w.center).dot(w.cross.orthogonal())
	for attempt in (2 if w.marked else 1):
		for offset in [0.,3.,-3.,7.,-7.,w.length]:
			var stop := clampf(along+offset,0,w.length)
			w.p = w.curb()+w.cross.orthogonal()*stop
			w.at = ground(w,w.p)
			if not endangered(w):
				w.retreat = w.p
				w.model.show()
				if urgent or attempt>0:
					w.model.position = w.at
					w.model.reset_physics_interpolation()
				else:
					w.p = previous
					w.at = ground(w,w.p)
				return
		if w.marked: w.side *= -1
	w.model.hide()
	w.retreat = w.p

func advance(w:Walker,dt:float):
	if w.signalized:
		var light:Mesh = lenses[walk_open(w)]
		for icon in w.icons:
			if icon.mesh!=light: icon.mesh = light
	var before := w.p
	var heading := w.cross*w.side
	if w.phase=="evading":
		if w.p!=w.retreat:
			heading = w.p.direction_to(w.retreat)
			w.p = w.p.move_toward(w.retreat,4.2*dt)
		else: w.hold -= dt
		if w.hold<=0:
			if not w.model.visible: evade(w)
			else: w.phase = "walking"
	elif w.phase=="waiting":
		heading = -heading
		w.hold -= dt
		if w.hold<=0.:
			if walk_open(w) and safe_entry(w):
				w.phase = "crossing"
				w.side *= -1
			else: w.hold = .18
	elif w.phase=="crossing":
		w.p = w.p.move_toward(w.curb(),WALK_SPEED*dt)
		if w.p==w.curb():
			w.outbound = true
			w.phase = "walking"
	else:
		var target := w.end() if w.outbound else w.curb()
		heading = w.p.direction_to(target)
		w.p = w.p.move_toward(target,w.speed*dt)
		if w.p==target:
			if w.marked and not w.outbound:
				w.phase = "waiting"
				w.hold = .66
			else: w.outbound = not w.outbound
	w.at = ground(w,w.p)
	if w.model.visible and endangered(w,w.phase!="evading" or w.p==w.retreat): evade(w)
	w.model.position = w.at
	if heading.length_squared()>.1:
		w.model.rotation.y = lerp_angle(w.model.rotation.y,atan2(-heading.x,-heading.y),minf(1.,dt*10.))
	w.model.animate(dt,0. if w.phase=="evading" and w.p==w.retreat else before.distance_to(w.p)/dt)

func tick(delta:float):
	if not enabled or game.traffic.density<=0:
		if walkers: clear()
		return
	if delta<=0 or not game.district: return
	position = -game.car.map_origin-get_parent().global_position
	var at := Vector2(game.car.map_position.x,game.car.map_position.z)
	next_scan -= delta
	var count := clampi(roundi(game.traffic.density*12),4,22)
	if (next_scan<=0 and (dirty or not walkers or anchor.distance_to(at)>39.)) or population!=count:
		next_scan = 1.
		population = count
		dirty = false
		anchor = at
		refresh()
	for w in walkers: advance(w,delta)

func eligible(r:Dictionary) -> bool:
	var tags:Dictionary = r.tags
	if tags.highway not in ["minor","residential","tertiary","secondary","primary","trunk"]: return false
	if tags.get("access") in ["private","no"] or tags.get("sidewalk")=="no" or tags.get("foot")=="no": return false
	if r.has("cut") or r.has("east_shift") or r.get("covered",false) or tags.has("tunnel") or tags.has("bridge"): return false
	if r.has("id"):
		if not roads.loaded.has(r.id) or roads.elevated.has(r.id): return false
		if tags.highway in ["trunk","primary"] and not (roads._downtown(anchor) or roads.missoula and anchor.length()<700. or tags.has("sidewalk")): return false
		return true
	return tags.highway!="trunk" and r.name!=""

func propose(list:Array,r:Dictionary,center:Vector2,outward:Vector2,length:float,marked:bool):
	if center.distance_to(anchor)>RADIUS or length<7.: return
	var w := Walker.new()
	w.live = not r.has("id")
	w.way = r.get("id","")
	w.center = center
	w.length = minf(length,42.)
	w.cross = -outward.orthogonal()
	w.half = r.width*.5
	w.marked = marked
	w.signalized = marked and not w.live
	w.group = "Brooks" in r.name if roads and roads.missoula and center.length()<25. else absf(outward.x)>absf(outward.y)
	w.side = -1. if hash(center)%2 else 1.
	list.append(w)

func signal_walks(list:Array):
	# Match the paint laid by roads._neighborhood_signal and _approach.
	for group in roads.signal_blocks.values():
		for junction in group:
			var origin:Vector2 = roads._v(junction.point)
			if origin.distance_to(anchor)>RADIUS+20: continue
			var brooks:bool = roads.missoula and origin.length()<1.
			if not brooks and not roads._downtown(origin): continue
			for id in junction.roads:
				var r:Dictionary = roads.by_id.get(id,{})
				if not r or not eligible(r): continue
				var index:int = r.nodes.find(junction.id)
				if index<0: continue
				for step in [-1,1]:
					var j:int = index+step
					if j<0 or j>=r.points.size() or (r.forward if step<0 else r.backward)<=0: continue
					var end:Vector2 = roads._v(r.points[j])
					var outward := origin.direction_to(end)
					var paint := 18.4 if brooks else 12.5
					if brooks:
						outward = origin.direction_to(roads._v(r.points[0 if step<0 else -1]))
					# Follow straight continuations over short shape-node
					# splits. Reject any extrapolation across a bend.
					while j+step>=0 and j+step<r.points.size() and origin.distance_to(end)<paint+18.:
						var point:Vector2 = roads._v(r.points[j+step])
						if absf((point-origin).cross(outward))>.55: break
						end = point
						j += step
					propose(list,r,origin+outward*paint,outward,minf(22.,(end-origin).dot(outward)-paint-4.),true)

func sidewalk_walks(list:Array):
	var visited := {}
	var lo:Vector2i = roads._cell(anchor-Vector2.ONE*RADIUS)
	var hi:Vector2i = roads._cell(anchor+Vector2.ONE*RADIUS)
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			for seg in roads.grid.get(Vector2i(x,z),[]):
				var a:Vector2 = seg[0]
				var b:Vector2 = seg[1]
				if visited.has(a) or a.distance_to(b)<26.: continue
				visited[a] = true
				var r:Dictionary = roads.by_id[seg[3]]
				if not eligible(r): continue
				var dir := a.direction_to(b)
				var start := clampf((anchor-a).dot(dir)-20.,8.,a.distance_to(b)-18.)
				var center := a+dir*start
				if roads.missoula and center.length()<36.: continue
				propose(list,r,center,dir,a.distance_to(b)-start-8.,false)

func live_walks(list:Array):
	var gen = game.generator()
	if not gen: return
	for key in gen.tiles:
		if not Rect2(gen.base(key),gen.base(key+Vector2i.ONE)-gen.base(key)).grow(RADIUS).has_point(anchor): continue
		for r in gen.tiles[key].roads:
			var a := Vector2(r.points[0][0],r.points[0][1])
			var b := Vector2(r.points[1][0],r.points[1][1])
			if a.distance_to(b)<24. or not eligible(r): continue
			var direction := a.direction_to(b)
			var center := Geometry2D.get_closest_point_to_segment(anchor,a+direction*8,b-direction*16)
			if center.distance_to(anchor)>RADIUS: continue
			if r.has("crossing") and r.crossing.size()>=2:
				center = a+direction*(r.crossing[0]+r.crossing[-1])*.5
				if minf(center.distance_to(a),center.distance_to(b))<7.: continue
				if center.distance_to(b)<center.distance_to(a):
					direction = -direction
					b = a
				propose(list,r,center,direction,center.distance_to(b)-8,true)
			else:
				propose(list,r,center,direction,center.distance_to(b)-8,false)

func overlaps_live_road(p:Vector2) -> bool:
	# Live sidewalks are paint. Check the drive network at T-junctions
	# where the source omitted a vertex in the long through street.
	var map = game.street_map
	var key:Vector2i = map.cell(p)
	for x in range(key.x-1,key.x+2):
		for y in range(key.y-1,key.y+2):
			for segment in map.grid.get(Vector2i(x,y),[]):
				var distance := p.distance_to(Geometry2D.get_closest_point_to_segment(p,segment[0],segment[1]))
				if distance<segment[2]+.25: return true
	return false

func clear_walk(w:Walker) -> bool:
	var query := PhysicsRayQueryParameters3D.new()
	query.exclude = [game.car.get_rid()]
	var space := get_world_3d().direct_space_state
	for i in (2 if w.marked else 1):
		if w.marked: w.side = -w.side
		var start := w.curb()
		var finish := w.end()
		if not game.district.available(start) or not game.district.available(finish): return false
		var from := ground(w,start)
		var to := ground(w,finish)
		if absf(from.y-to.y)>.19*w.length: return false
		query.from = from-game.car.map_origin+Vector3.UP*.94
		query.to = to-game.car.map_origin+Vector3.UP*.94
		if space.intersect_ray(query): return false
		for j in range(ceili(w.length/3.)+1):
			var p := start.move_toward(finish,j*3.)
			if w.live:
				if overlaps_live_road(p): return false
			elif roads._occupied(p,w.way,.2): return false
			var foot:Vector3 = ground(w,p)-game.car.map_origin
			query.from = foot+Vector3.UP*1.7
			query.to = foot-Vector3.UP*.24
			var hit := space.intersect_ray(query)
			if not hit or absf(hit.position.y-foot.y)>.22: return false
			if not w.live and not hit.collider.get_meta("sidewalk",false):
				if not (roads.missoula and p.length()<30. and w.marked): return false
	return true

func refresh():
	for w in walkers.duplicate():
		var distance:float = w.center.distance_to(anchor)
		var outside:bool = distance>RADIUS+58. or (distance>110. and not game.traffic.on_screen(w.at))
		if outside or (w.live and not game.generator().available(w.center)) or (not w.live and not roads.loaded.has(w.way)):
			remove(w)
	while walkers.size()>population: remove(walkers.back())
	if walkers.size()>=population: return
	var list := []
	if roads:
		signal_walks(list)
		sidewalk_walks(list)
	live_walks(list)
	list.sort_custom(func(a,b):
		if a.marked!=b.marked: return a.marked
		return a.center.distance_squared_to(anchor)<b.center.distance_squared_to(anchor))
	for w in list:
		if walkers.size()>=population: break
		if walkers.any(func(other): return other.center.distance_to(w.center)<16.): continue
		if not clear_walk(w): continue
		var style := absi(hash(w.center))%256
		w.speed = 1.17+(style%6)*.073
		w.p = w.curb().lerp(w.end(),.33+(style%6)*.084)
		w.at = ground(w,w.p)
		if endangered(w): continue
		w.model = Model.new()
		w.model.dress(wardrobe,style)
		w.model.position = w.at
		add_child(w.model)
		if w.signalized: signs(w)
		walkers.append(w)
