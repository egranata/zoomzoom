extends RefCounted
# Local, directed road network. Shared map nodes are authoritative on
# prepared roads. Raw vector tiles have no node IDs, so use the router's
# sub-metre seam tolerance but never join two crossing through edges.
const Geo = preload("res://places/geo.gd")
const Router = preload("res://places/router.gd")
const Speed = preload("res://traffic/speed.gd")
const SPEEDS = Speed.SPEEDS
const MPH = Speed.MPH
var edges := []
var exits := {}
var incoming := {}
var signals := {}
var hub := ""
var movements := {}
var router = Router.new()
var rng := RandomNumberGenerator.new()

static func v(p:Array) -> Vector2:
	return Vector2(p[0],p[1])

static func limit(tags:Dictionary,direction:String) -> float:
	return Speed.limit(tags,direction)

func collect_pack(pack:Dictionary):
	for rule in pack.get("restrictions",[]):
		var key := str(rule.via)
		if not router.rules.has(key): router.rules[key] = []
		router.rules[key].append(rule)

func build(game,center:Vector2):
	edges.clear()
	exits.clear()
	incoming.clear()
	signals.clear()
	movements.clear()
	router = Router.new()
	var d = game.district
	var roads := []
	var box := Rect2(center-Vector2.ONE*680.,Vector2.ONE*1360.)
	if not game.live:
		# Reuse the scenery's segment index. A long highway way can start
		# many kilometres outside this region and still pass beside us.
		var seen := {}
		var lo:Vector2i = d.roads._cell(box.position)
		var hi:Vector2i = d.roads._cell(box.end)
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				for seg in d.roads.grid.get(Vector2i(x,y),[]):
					if seen.has(seg[3]): continue
					seen[seg[3]] = true
					roads.append(d.roads.by_id[seg[3]])
		for block in d.roads.signal_blocks.values():
			for j in block: signals[j.id] = true
		if d.roads.missoula:
			hub = d.data.origin.id
			for c in d.data.connectors:
				if c.junction==hub: movements[[c.from,int(c.from_lane)]] = c
		collect_pack(d.data)
		for pack in d.stream.active.values(): collect_pack(pack)
	var gen = game.generator()
	if gen:
		for tile in gen.tiles.values():
			for r in tile.roads:
				if box.intersects(Rect2(v(r.points[0]),v(r.points[1])-v(r.points[0])).abs(),true): roads.append(r)
	var links := {}
	var segments := []
	for r in roads:
		var tags:Dictionary = r.tags
		if not tags.get("highway") in SPEEDS or Geo.private_approach(r): continue
		if tags.get("tunnel") in ["yes","building_passage"] and not r.get("covered",false): continue
		if tags.get("motorcar",tags.get("motor_vehicle",tags.get("vehicle",tags.get("access","")))) in ["no","private","destination"]: continue
		var nodes:Array = r.get("nodes",[])
		if not nodes:
			nodes = [router.vertex(v(r.points[0])),router.vertex(v(r.points[1]))]
		for i in nodes.size():
			links[nodes[i]] = links.get(nodes[i],0)+(1 if i==0 or i==nodes.size()-1 else 2)
		segments.append([r,nodes])
	for item in segments:
		var r:Dictionary = item[0]
		var nodes:Array = item[1]
		var start := 0
		for i in range(1,nodes.size()):
			var key = nodes[i]
			if i<nodes.size()-1 and links[key]==2 and not signals.has(key) and key not in r.get("stops",[]) and not router.rules.has(key): continue
			var points := PackedVector2Array()
			for j in range(start,i+1):
				var p := v(r.points[j])
				if points.is_empty() or points[-1].distance_to(p)>.05: points.append(p)
			if points.size()>=2:
				add_edge(r,nodes[start],key,points,true)
				points.reverse()
				add_edge(r,key,nodes[start],points,false)
			start = i

func add_edge(r:Dictionary,u,w,points:PackedVector2Array,forward:bool):
	var one = r.get("oneway",r.tags.get("oneway",1 if r.tags.get("junction")=="roundabout" else 0))
	var divided:bool = one in [1,"1","yes","true",-1,"-1"]
	if divided and forward==(one in [-1,"-1"]): return
	var direction := "forward" if forward else "backward"
	var count := int(r.get(direction,1))
	if count<=0: return
	var lanes := int(r.get("lanes",1 if divided else 2))
	var width := float(r.width)/maxi(1,lanes)
	if width<2.25: return
	var path := Curve2D.new()
	path.bake_interval = 4.
	for p in points: path.add_point(p)
	var length := path.get_baked_length()
	if length<.5: return
	var first := points[0].direction_to(points[1])
	var last := points[-2].direction_to(points[-1])
	var central:bool = w is String and w==hub
	var prefix := 24. if u is String and u==hub else minf(length*.25,9.)
	var suffix := 24. if central else minf(length*.25,9.)
	if prefix+suffix>=length: return
	var turns := str(r.tags.get("turn:lanes:"+direction,r.tags.get("turn:lanes","") if divided else "")).split("|")
	var edge := {"u":u,"v":w,"way":r.get("id",""),"kind":r.tags.highway,"name":r.name,"path":path,
		"length":length,"count":count,"width":width,"first":first,"last":last,"direction":direction,
		"limit":limit(r.tags,direction),"tags":r.tags,"turns":turns,"origin":points[0],"end":points[-1],
		"start":prefix,"finish":length-suffix,"offset":float(r.width)*.5-width*(count-.5),
		"signal":signals.has(w),"stop":w in r.get("stops",[]) or r.tags.get("stop")=="all",
		"group":"Brooks" in r.name if central else absf(last.x)>absf(last.y)}
	edges.append(edge)
	if not exits.has(u): exits[u] = []
	exits[u].append(edge)
	if not incoming.has(w): incoming[w] = []
	incoming[w].append(edge)

static func way_point(e:Dictionary,s:float,lane:int) -> Vector2:
	var p:Curve2D = e.path
	var f := p.sample_baked(s-.8).direction_to(p.sample_baked(s+.8))
	return p.sample_baked(s)-f.orthogonal()*(e.offset+lane*e.width)

func choose(e:Dictionary,lane:int) -> Dictionary:
	var options := []
	var total := 0.
	for b in exits.get(e.v,[]):
		if is_same(b.v,e.u) or not router.legal(e,b): continue
		var angle:float = e.last.angle_to(b.first)
		if absf(angle)>2.45: continue
		var turn := "through" if absf(angle)<.62 else ("right" if angle>0. else "left")
		var target := clampi(lane,0,b.count-1)
		var control := {}
		if e.v is String and e.v==hub:
			control = movements.get([e.way,lane],{})
			if control.get("to")!=b.way: continue
			target = int(control.to_lane)
			turn = control.turn
		else:
			var allowed:String = e.turns[lane] if e.turns.size()==e.count else ""
			if allowed and allowed!="none":
				if not turn in allowed and not (turn=="through" and "merge" in allowed): continue
			elif turn=="left" and lane>0 or turn=="right" and lane<e.count-1: continue
			if turn=="right" or (e.kind=="motorway_link" and b.kind=="motorway" and angle<0.): target = b.count-1
			elif turn=="left": target = 0
			elif e.count!=b.count:
				# Prefer a matching through lane when a turn pocket opens.
				var best := INF
				for j in b.count:
					var extra := 0.
					if b.turns.size()==b.count and "through" not in b.turns[j] and rng.randf()>.2: extra = 10.
					var distance := absf((e.offset+lane*e.width)-(b.offset+j*b.width))+extra
					if distance<best:
						best = distance
						target = j
		if target>=b.count: continue
		var weight := 4. if turn=="through" else 1.
		if b.kind=="motorway_link" and e.kind=="motorway":
			if lane!=e.count-1 and angle>=0. or lane!=0 and angle<0.: continue
			weight = .8
		total += weight
		options.append({"edge":b,"lane":target,"turn":turn,"control":control,"weight":total})
	var pick := rng.randf()*total
	for op in options:
		if pick<=op.weight: return op
	return {}

# Each leg contains an approach, its stop position, and the connector
# into the following leg. Curated movements use the pack's measured lane
# paths verbatim. Elsewhere ease between the two actual lane tangents.
func plan(e:Dictionary,lane:int) -> Dictionary:
	var link := choose(e,lane)
	var line := Curve2D.new()
	line.bake_interval = 2.
	var path:Curve2D = e.path
	var length := float(e.finish-e.start)
	var n := maxi(1,ceili(length/5.))
	for j in n+1:
		line.add_point(way_point(e,e.start+length*j/n,lane))
	var join := line.get_baked_length()
	var bar := join
	var turn := "through"
	var goal := line.get_point_position(line.point_count-1)
	if link:
		var b:Dictionary = link.edge
		turn = link.turn
		goal = way_point(b,b.start,link.lane)
		if link.control:
			for pair in link.control.points: line.add_point(v(pair))
			line.add_point(goal)
		else:
			var a := line.get_point_position(line.point_count-1)
			var distance := minf(a.distance_to(goal)*.4,8.)
			for j in range(1,9):
				line.add_point(a.bezier_interpolate(a+e.last*distance,goal-b.first*distance,goal,j/8.))
		if e.signal: bar += e.length-e.finish-(20.6 if e.v is String and e.v==hub else 16.)-2.55
		elif e.stop: bar += e.length-e.finish-2.55
		else: bar -= 1.
	var junction:bool = exits.get(e.v,[]).size()>2 or incoming.get(e.v,[]).size()>2
	var merging:bool = e.kind.ends_with("_link") and link and link.edge.kind in ["trunk","motorway"]
	var main:bool = e.kind=="motorway" and turn=="through"
	var governed:bool = e.signal or e.stop or merging or (junction and not main)
	return {"edge":e,"lane":lane,"line":line,"link":link,"turn":turn,"join":join,"goal":goal,
		"length":line.get_baked_length(),"bar":bar,"governed":governed,"merge":merging,
		"admitted":false,"arrived":INF,"dwell":0.}
