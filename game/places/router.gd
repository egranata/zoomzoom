extends RefCounted

# Each A* vertex represents a directed piece of street. Transitions therefore
# retain the incoming way at an intersection, including for only_* turns.
class Streets extends AStar2D:
	var edges := []
	func _compute_cost(a:int,b:int) -> float:
		return (edges[a].cost+edges[b].cost)*.5

var graph := Streets.new()
var outgoing := {}
var rules := {}
var pieces := []
var seams := {}
var raw_nodes := {}
var ends := {}
var raw_grid := {}
var nearest := [{},{}]
var targets := []
var chart
var background := PackedVector2Array()

func vertex(p:Vector2):
	var k := Vector2i(p.floor())
	for x in range(k.x-1,k.x+2):
		for y in range(k.y-1,k.y+2):
			var other = raw_nodes.get(Vector2i(x,y))
			if other!=null and p.distance_to(other)<.65: return other
	raw_nodes[k] = p
	return p

func collect(roads:Array):
	for road in roads:
		if preload("res://places/geo.gd").private_approach(road): continue
		var tags:Dictionary = road.get("tags",{})
		if tags.get("motorcar",tags.get("motor_vehicle",tags.get("vehicle",tags.get("access","")))) in ["no","private"]: continue
		if tags.get("highway") in ["footway","steps","cycleway","pedestrian","path","construction","proposed"] or (tags.get("tunnel") in ["yes","building_passage"] and not road.get("covered",false)): continue
		var nodes:Array = road.get("nodes",[])
		var one = road.get("oneway",tags.get("oneway",1 if tags.get("junction")=="roundabout" else 0))
		var forward:bool = road.get("forward",1)>0 and one not in [-1,"-1"]
		var back:bool = road.get("backward",1)>0 and one not in [1,"1","yes","true"]
		if not forward and not back: continue
		var title:String = road.get("name","")
		if not title: title = tags.get("ref","")
		if not title: title = "the road"
		for i in range(1,road.points.size()):
			var a := Vector2(road.points[i-1][0],road.points[i-1][1])
			var b := Vector2(road.points[i][0],road.points[i][1])
			if a.distance_to(b)<.01: continue
			var u = str(nodes[i-1]) if nodes else vertex(a)
			var v = str(nodes[i]) if nodes else vertex(b)
			if u==v: continue
			if not nodes and chart:
				for t in [u,v]:
					for axis in 2:
						if absf(t[axis]-roundf(t[axis]/250.)*250.)<.01 and chart.installed(t-Vector2.RIGHT.rotated(axis*PI/2)*.5)!=chart.installed(t+Vector2.RIGHT.rotated(axis*PI/2)*.5):
							seams[t] = {}
			var segment := {"tags":tags,"a":a,"b":b,"u":u,"v":v,"way":str(road.get("id",pieces.size())),"title":title,"f":forward,"r":back,"cuts":{}}
			# Prefer through streets over dirt tracks and service alleys.
			# Keep the latter reachable and report actual metres to GPS.
			if tags.get("highway")=="track": segment.weight = 2.
			elif tags.get("highway")=="service": segment.weight = 1.5
			pieces.append(segment)
			if not nodes and tags.get("highway") not in ["motorway","trunk"] and not tags.has("bridge") and not road.get("covered",false):
				for endpoint in [u,v]: ends[endpoint] = ends.get(endpoint,0)+1
				var box := Rect2(a,b-a).abs().grow(.65)
				for x in range(floori(box.position.x/50.),floori(box.end.x/50.)+1):
					for y in range(floori(box.position.y/50.),floori(box.end.y/50.)+1):
						var key := Vector2i(x,y)
						if not raw_grid.has(key): raw_grid[key] = []
						raw_grid[key].append(segment)
			background.append(a)
			background.append(b)
			for k in 2:
				consider(nearest[k],targets[k],segment)

# Simplified vector tiles can drop the intermediate vertex where a side
# street ends. Split only at a dangling endpoint, never at a crossing of
# two through-segments or between separately identified prepared nodes.
func join_ends():
	for p in ends:
		if ends[p]!=1: continue
		var hit := {}
		for s in raw_grid.get(Vector2i((p/50.).floor()),[]):
			if p==s.u or p==s.v: continue
			consider(hit,p,s)
		if hit.get("distance",INF)<.65: cut(hit,p)

func consider(hit:Dictionary,p:Vector2,s:Dictionary):
	var q := Geometry2D.get_closest_point_to_segment(p,s.a,s.b)
	var d := q.distance_to(p)
	if d>=hit.get("distance",INF): return
	hit.distance = d
	hit.point = q
	hit.segment = s

func cut(hit:Dictionary,id):
	var s:Dictionary = hit.segment
	var t:float = s.a.distance_to(hit.point)/s.a.distance_to(s.b)
	if t<.00001: return s.u
	if t>.99999: return s.v
	if not s.cuts.has(t): s.cuts[t] = id
	return s.cuts[t]

func edge(a:Vector2,b:Vector2,u,v,s:Dictionary,reverse:=false):
	var n := graph.edges.size()
	graph.add_point(n,(a+b)*.5)
	graph.edges.append({"tags":s.get("tags",{}),"reverse":reverse,"a":a,"b":b,"u":u,"v":v,"way":s.way,"title":s.title,"cost":a.distance_to(b)*s.get("weight",1.)})
	if not outgoing.has(u): outgoing[u] = []
	outgoing[u].append(n)

func legal(a:Dictionary,b:Dictionary) -> bool:
	var only := false
	var allowed := false
	for rule in rules.get(a.v,[]):
		if str(rule.from)!=a.way: continue
		if rule.restriction.begins_with("only_"):
			only = true
			if str(rule.to)==b.way: allowed = true
		elif str(rule.to)==b.way and (rule.restriction!="no_u_turn" or a.way!=b.way or a.u==b.v): return false
	return allowed or not only

func solve(start:Vector2,end:Vector2,groups:Array,restrictions:Array=[],frame=null) -> Dictionary:
	chart = frame
	targets = [start,end]
	for rule in restrictions:
		var via := str(rule.via)
		if not rules.has(via): rules[via] = []
		rules[via].append(rule)
	for roads in groups: collect(roads)
	for i in 2:
		if nearest[i].get("distance",INF)>(90 if i==0 else 240):
			return {"error":"No nearby mapped road at "+("the car." if i==0 else "the destination. Prepare more scenery or choose another point.")}
	join_ends()
	var aliases := {}
	for p in seams:
		for s in pieces:
			if s.u is String: consider(seams[p],p,s)
		if seams[p].get("distance",INF)<5: aliases[p] = cut(seams[p],p)
	var u = cut(nearest[0],"@start")
	var v = cut(nearest[1],"@finish")
	u = aliases.get(u,u)
	v = aliases.get(v,v)
	for s in pieces:
		var prev = aliases.get(s.u,s.u)
		var at:Vector2 = s.a
		s.cuts[1.] = aliases.get(s.v,s.v)
		var marks:Array = s.cuts.keys()
		marks.sort()
		for t in marks:
			var pos:Vector2 = s.a.lerp(s.b,t)
			var node = s.cuts[t]
			if s.f: edge(at,pos,prev,node,s)
			if s.r: edge(pos,at,node,prev,s,true)
			prev = node
			at = pos
	var first := graph.edges.size()
	var dummy := {"title":"","way":""}
	edge(nearest[0].point,nearest[0].point,null,u,dummy)
	edge(nearest[1].point,nearest[1].point,v,null,dummy)
	for i in range(first+1):
		var e:Dictionary = graph.edges[i]
		for j in outgoing.get(e.v,[]):
			if j==first+1 or i==first or legal(e,graph.edges[j]):
				graph.connect_points(i,j,false)
	var path := graph.get_id_path(first,first+1)
	if path.is_empty(): return {"error":"No connected driving route on available roads. Try another destination."}
	var points := PackedVector2Array([nearest[0].point])
	var speeds := PackedFloat32Array()
	var names := []
	var length := 0.
	for i in path:
		if i>=first: continue
		var e:Dictionary = graph.edges[i]
		length += points[-1].distance_to(e.b)
		points.append(e.b)
		names.append(e.title)
		speeds.append(preload("res://traffic/speed.gd").limit(e.tags,"backward" if e.reverse else "forward"))
	return {"points":points,"speeds":speeds,"names":names,"length":length,"roads":background,"snap":nearest[1].distance}

# Decode verified road data along the corridor without mounting distant meshes.
func plan(start:Vector2,end:Vector2,groups:Array,restrictions:Array,frame,source:Dictionary) -> Dictionary:
	if source:
		for band in source.bands:
			var spec:Dictionary = source.bands[band]
			var bytes:PackedByteArray = source.stream.verified("user://m3/"+spec.sha+".bin",spec)
			if bytes.is_empty() and not source.offline:
				bytes = source.stream.verified(source.root+band+".bin",spec)
			if bytes.is_empty(): continue
			if spec.has("raw_size"): bytes = bytes.decompress(spec.raw_size,FileAccess.COMPRESSION_GZIP)
			var pack = JSON.parse_string(bytes.get_string_from_utf8())
			if pack is Dictionary: groups.append(pack.roads)
	return solve(start,end,groups,restrictions,frame)
