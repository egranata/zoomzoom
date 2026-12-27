extends Node3D

# Road cross-sections use the same right-hand lane order as the packer.
# Each surface batch shares UVs in world metres, including across junctions.
const ROAD := Color("55585d")
const IVORY := Color("f4f2df")
const YELLOW := Color("f8bf3c")
const WALK := Color("c2bdb3")
const STEEL := Color("696e72")
const BLACK := Color("252933")
const LIGHTS := ["red", "yellow", "green"]
const LENS := [Color("ff2724"), Color("ffb30a"), Color("0aff85")]
const STEP := 2.4
const GRID := 24.0
var elapsed := 0.0
var terrain: Callable
var region := ""
var missoula := false
var asphalt := SurfaceTool.new()
var trails := SurfaceTool.new()
var paint := SurfaceTool.new()
var walks := SurfaceTool.new()
var grid := {}
var bulbs := {}
var current := {}
var approaches := []
var by_id := {}
var open_portals := {}
const Clearance = preload("res://seattle_clearance.gd")
var ends := {}
var pavement: Array[ShaderMaterial] = []
var fixtures := SurfaceTool.new()
var lamp_heads := {}
var light_sites := PackedVector2Array()
var lane_uv := Vector2(-1,-1)
var walk_uv := Vector2.ZERO
var shoulder_uv := Vector2.ZERO
var sign_sites: Array[Vector2] = []
var batch := 0

# A way has one stable owner, with a reference in each cell along its path.
# This keeps roads crossing cell boundaries continuous without duplicate bodies.
const BLOCK := 260.0
const PREFETCH := 1360.0
const KEEP := 1820.0
var blocks := {}
var references := {}
var signal_blocks := {}
var sign_blocks := {}
var hubs := {}
var turns := {}
var merges := {}
var approaches_map := []
var pending: Array[Vector2i] = []
var loaded := {}
var active_cells := {}
var evictions := 0
var active_road := ""
var elevated := {}
var approaches_90 := {}
var barriers := PackedVector3Array()
var loading := false
var loading_key := Vector2i.ZERO
var way_cursor := 0
var signal_cursor := 0
var last_focus := Vector2(INF,INF)
var members := {}

func _block(p: Vector2) -> Vector2i:
	return Vector2i((p/BLOCK).floor())

func _queue_road(r: Dictionary, adding: bool) -> void:
	var owner := _block(_v(r.points[0]))
	if adding:
		if not blocks.has(owner): blocks[owner] = []
		blocks[owner].append(r)
	else:
		blocks[owner].erase(r)
		if blocks[owner].is_empty(): blocks.erase(owner)
	var last := owner
	for i in range(1,r.points.size()):
		var a := _v(r.points[i-1])
		var b := _v(r.points[i])
		var n := maxi(1,ceili(a.distance_to(b)/(BLOCK*0.5)))
		for j in range(1,n+1):
			var key := _block(a.lerp(b,float(j)/n))
			if key == last: continue
			if key != owner:
				if adding:
					if not references.has(key): references[key] = {}
					references[key][owner] = references[key].get(owner,0)+1
				else:
					references[key][owner] -= 1
					if not references[key][owner]: references[key].erase(owner)
					if references[key].is_empty(): references.erase(key)
			last = key

func _attach(node: Node3D) -> void:
	members.nodes.append(node)
	add_child(node)

func _begin(key: Vector2i) -> void:
	loading = true
	loading_key = key
	way_cursor = 0
	signal_cursor = 0
	members = {"nodes":[],"lights":[],"lamps":[]}

func _load(key: Vector2i, deadline := 0) -> void:
	if not loading: _begin(key)
	assert(key == loading_key)
	var ways: Array = blocks.get(key,[])
	while way_cursor < ways.size():
		var r: Dictionary = ways[way_cursor]
		if not _road(r,deadline): return
		way_cursor += 1
		if deadline and Time.get_ticks_usec() >= deadline: return
	var junctions: Array = signal_blocks.get(key,[])
	while signal_cursor < junctions.size():
		_neighborhood_signal(junctions[signal_cursor])
		signal_cursor += 1
		if deadline and Time.get_ticks_usec() >= deadline: return
	if missoula and key == Vector2i.ZERO:
		for r in approaches_map: _approach(r,_v(r.points[-1]).length()<0.5)
	if missoula and key == _block(Vector2(-4.3,-196.47)): _bitterroot_crossing()
	for item in sign_blocks.get(key,[]):
		if item.size()==3: _limit_sign(_frame(item[0],item[1]),item[2])
		else: _render_sign(item[0],item[1],item[2],item[3])
	_turn_pavement(key)
	_finish_fixtures()
	_finish_batch()
	if members.lamps:
		current.clear()
		_refresh()
	for r in ways: loaded[r.id] = key
	active_cells[key] = members
	members = {}
	loading = false

func _evict(key: Vector2i) -> void:
	var cell: Dictionary = active_cells[key]
	for r in blocks.get(key,[]): loaded.erase(r.id)
	for p in cell.lights:
		lamp_heads.erase(p)
		var index := light_sites.find(p)
		if index >= 0: light_sites.remove_at(index)
	for pair in cell.lamps: bulbs[pair[0]].erase(pair[1])
	for node in cell.nodes:
		remove_child(node)
		node.queue_free()
	if missoula and key == Vector2i.ZERO: approaches.clear()
	active_cells.erase(key)
	evictions += 1

func _distances(pos: Vector2, radius: float) -> Dictionary:
	var distances := {}
	var center := _block(pos)
	var cells := ceili(radius/BLOCK)
	for x in range(center.x-cells,center.x+cells+1):
		for z in range(center.y-cells,center.y+cells+1):
			var key := Vector2i(x,z)
			var distance := (Vector2(key)*BLOCK+Vector2.ONE*BLOCK*0.5).distance_to(pos)
			if distance > radius: continue
			if blocks.has(key) or signal_blocks.has(key) or sign_blocks.has(key) or merges.has(key) or turns.has(key):
				distances[key] = minf(distance,distances.get(key,INF))
			for owner in references.get(key,{}):
				distances[owner] = minf(distance,distances.get(owner,INF))
	return distances

func _trim(distances: Dictionary) -> void:
	for key in active_cells.keys():
		if not distances.has(key): _evict(key)

func evict_far(pos: Vector2, radius: float) -> void:
	# Avoid dropping collision directly beneath the vehicle under pressure.
	var keep := _distances(pos,maxf(440,radius))
	if loading and not keep.has(loading_key): _load(loading_key)
	_trim(keep)
	for i in range(pending.size()-1,-1,-1):
		if not keep.has(pending[i]): pending.remove_at(i)

func update_focus(pos: Vector2) -> void:
	var teleport := last_focus.distance_squared_to(pos)>140.0*140.0
	last_focus = pos
	pending.clear()
	var distances := _distances(pos,950 if region=="seattle" else KEEP)
	if loading and (teleport or not distances.has(loading_key)): _load(loading_key)
	_trim(distances)
	var urgent := 545.0 if teleport else 330.0
	for key in distances:
		if active_cells.has(key): continue
		if distances[key] < urgent:
			if loading: _load(loading_key)
			if not active_cells.has(key): _load(key)
		elif distances[key] < (690 if region=="seattle" else PREFETCH) and not (loading and loading_key == key):
			pending.append(key)
	pending.sort_custom(func(a,b): return distances[a]>distances[b])

func _process(_delta: float) -> void:
	if not loading and pending.is_empty(): return
	var deadline := Time.get_ticks_usec()+1450
	while (loading or pending) and Time.get_ticks_usec() < deadline:
		var key: Vector2i = loading_key if loading else pending.pop_back()
		if not active_cells.has(key): _load(key,deadline)

# A positive OSM layer also occurs on small creek crossings. Only lift
# arterial approaches over a lower road when one actually passes underneath.
func _over_road(r: Dictionary) -> bool:
	for i in range(1,r.points.size()):
		var a := _v(r.points[i-1])
		var b := _v(r.points[i])
		var lo := _cell(a.min(b))
		var hi := _cell(a.max(b))
		for x in range(lo.x,hi.x+1):
			for z in range(lo.y,hi.y+1):
				for edge in grid.get(Vector2i(x,z),[]):
					if edge[3] == r.id: continue
					if int(by_id[edge[3]].tags.get("layer",0)) >= int(r.tags.get("layer",0)): continue
					var p = Geometry2D.segment_intersects_segment(a,b,edge[0],edge[1])
					if p != null and p.distance_to(_v(r.points[0])) > 1 and p.distance_to(_v(r.points[-1])) > 1:
						return true
	return false

func _crest(a: Vector2,b: Vector2) -> float:
	var axis := a.direction_to(b)
	var peak := -INF
	var span := a.distance_to(b)
	for sample in range(-40,ceili(span)+41,10):
		var probe := a+axis*sample
		var extra := 5.65 if sample>=0 and sample<=span else 1.15
		peak = maxf(peak,terrain.call(probe.x,probe.y)+extra)
	return peak

func _paired_crest(r: Dictionary,a: Vector2,b: Vector2) -> float:
	# The two decks of a divided street can meet the same short connector.
	# Align their levels before blending the surrounding junction into grade.
	var peak := _crest(a,b)
	var key := _cell(a)
	var checked := {r.id:true}
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			for edge in grid.get(Vector2i(x,z),[]):
				var id: String = edge[3]
				if checked.has(id): continue
				checked[id] = true
				var other: Dictionary = by_id[id]
				if other.tags.get("bridge")!="yes" or other.tags.highway!=r.tags.highway: continue
				var c := _v(other.points[0])
				var d := _v(other.points[-1])
				if minf(maxf(c.distance_to(a),d.distance_to(b)),maxf(c.distance_to(b),d.distance_to(a)))<24.0:
					peak = maxf(peak,_crest(c,d))
	return peak

func _profile(r: Dictionary) -> void:
	if region=="seattle":
		if r.has("clearance"): elevated[r.id] = true
		return
	if not r.tags.has("bridge") or r.tags.bridge=="no": return
	var a := _v(r.points[0])
	var b := _v(r.points[-1])
	var span := a.distance_to(b)
	if span<20.0: return
	var freeway: bool = r.tags.highway in ["motorway","motorway_link"]
	var arterial: bool = (road_refs.has(r.id) or region=="elko") and (region=="elko" or r.tags.highway in ["trunk","trunk_link","primary","primary_link"]) and int(r.tags.get("layer",0))>0 and _over_road(r) and not freeway
	freeway = freeway or arterial
	# Terrain samples in a deep underpass describe the lower road. Carry
	# the upper grade across the cut instead of tracing a trench on the deck.
	var crest := -INF
	if freeway and (road_refs.has(r.id) or region=="elko"):
		crest = _paired_crest(r,a,b) if arterial else _crest(a,b)
	elevated[r.id] = [a,b,span,freeway,crest]
	if not freeway: return
	# Extend the elevated road onto incident ramps and carriageways, but
	# never raise an unrelated crossing just because it is close in plan.
	for k in [0,-1]:
		var endpoint := _v(r.points[k])
		var todo := [r.nodes[k]]
		var seen := {r.id:true}
		while todo:
			var node: String = todo.pop_back()
			for link in ends.get(node,[]):
				if seen.has(link.id): continue
				seen[link.id] = true
				var adjacent: Dictionary = by_id[link.id]
				if arterial and region=="elko":
					if adjacent.tags.highway=="motorway": continue
				elif arterial:
					if not adjacent.tags.highway in ["trunk","trunk_link","primary","primary_link","motorway_link"]: continue
				elif not adjacent.tags.highway in ["motorway","motorway_link"]: continue
				if not approaches_90.has(link.id): approaches_90[link.id] = []
				var path: Array = []
				# A cloverleaf ramp can return beneath its own departure
				# bridge. Measure lift along the first 135 m of that ramp.
				var forward: bool = adjacent.nodes[0] == node
				var along: bool = adjacent.tags.highway.ends_with("_link")
				if along and missoula and arterial:
					# Keep radial grades continuous across short split ways at
					# Wye, except where a loop returns beneath the bridge.
					along = false
					var inside := false
					var outside := false
					for i in adjacent.points.size():
						var q := _v(adjacent.points[i if forward else -1-i])
						if q.distance_to(endpoint)>=135: outside = inside
						elif outside:
							along = true
							break
						else: inside = true
				if along:
					var from := _v(adjacent.points[0 if forward else -1])
					var distance := endpoint.distance_to(from)
					for i in range(1,adjacent.points.size()):
						var to := _v(adjacent.points[i if forward else -1-i])
						path.append([from,to,distance])
						distance += from.distance_to(to)
						if distance>=135: break
						from = to
				approaches_90[link.id].append([endpoint,crest,path,40.0 if region=="elko" and arterial else 5.0])
				for side in [0,-1]:
					if _v(adjacent.points[side]).distance_to(endpoint)<145:
						todo.append(adjacent.nodes[side])

# The DEM follows the lake bed up the steep Medina shoreline. Blend
# both carriageways and their merging ramps onto one approach deck.
const MEDINA := ["540527769","738066017","566433355","411940573","566433357",
	"413207137","459077547","566433356","566433359"]

func deck_height(p: Vector2, id: String) -> float:
	var ground: float = terrain.call(p.x,p.y)
	if region=="seattle":
		var road: Dictionary = by_id.get(id,{})
		# East of the 92nd Avenue crossing the DEM drops over a short
		# diagonal. Carry the eastbound deck through that crest.
		if p.x>8930. and id in ["290255685","913036484","913036483","290255687"]:
			var profile := lerpf(51.7,45.8,smoothstep(8965.,9070.,p.x))
			return lerpf(ground,maxf(ground,profile),smoothstep(8930.,8965.,p.x))
		# NE 160th meets the I-405 ramps on level ground. Leave a flat
		# junction across the full paved width before each bridge taper.
		if id in ["159941962","55198736"]: return ground
		if id in ["428239556","428239583","428239600"]:
			var west := id=="428239556"
			var foot := Vector2(11115.458,-13237.424) if west else Vector2(11270.641,-13389.244)
			var deck := Vector2(11164.97,-13285.766) if west else Vector2(11228.066,-13348.496)
			var run := (p-foot).dot(foot.direction_to(deck))
			return ground+5.65*clampf((run-12.)/(foot.distance_to(deck)-12.),0.,1.)
		# Carry the Mount Baker exit onto the bridge approach without
		# adding the old three-metre lift at the tunnel mouth.
		if id in ["98733142","4744325","98733144","14380236"] and p.x<3620.:
			var deck := 41.8-maxf(0.,p.x-3564.1)*.088
			var ramp := 5.65*smoothstep(3564.,3591.,p.x)
			return lerpf(maxf(deck,ground+ramp),ground+5.65,smoothstep(3600.,3620.,p.x))
		if road.has("cut") and road.cut!="passage":
			return preload("res://cuttings.gd").floor_y(road.cut,p,ground)
		if road.has("crossing"):
			var cross_section:Array = road.crossing
			var offset:float = cross_section[2]*(1.-smoothstep(cross_section[3],cross_section[4],p.distance_to(_v(cross_section))))
			# Return to grade before the Convention Place entrance.
			if cross_section[0]==421: offset *= 1.-smoothstep(1160.,1240.,p.y)
			ground += offset
		if road.has("stack_lift"):
			# A common offset keeps neighboring lanes and elevated decks
			# aligned even when their centerlines have different sampling.
			var span: Array = road.stack_lift
			var site := Vector2(clampf(p.x,span[0],span[1]),span[2])
			ground += 6.2*(1.-smoothstep(78.,190.,p.distance_to(site)))
		if id in ["6405357","421921181","6346529"]:
			ground += Clearance.grade(p,id)
		if not road.has("lift") and not road.has("lid_lift"): return ground
		var nearest := INF
		var minimum: float = road.get("clearance",0.)
		var rise := minimum
		var a := _v(road.points[0])
		for i in range(1,road.points.size()):
			var b := _v(road.points[i])
			var foot := Geometry2D.get_closest_point_to_segment(p,a,b)
			var distance := foot.distance_squared_to(p)
			if distance<nearest:
				nearest = distance
				rise = minimum
				if road.has("lift"):
					rise = maxf(minimum,maxf(road.lift[i-1]-a.distance_to(foot)*.085,road.lift[i]-b.distance_to(foot)*.085))
				if road.has("lid_lift"):
					var t := a.distance_to(foot)/maxf(.001,a.distance_to(b))
					rise = maxf(rise,lerpf(road.lid_lift[i-1],road.lid_lift[i],t))
			a = b
		# The I-5 deck profile tapers as far as Fifth. At street level all
		# overlapping pavement must use the same plane across the full lane
		# width, including each crossing road and the signal markings.
		if minimum==0. and p.y>1450 and p.y<2330:
			var across := absf(p.x-314.2-(p.y-1829.594)*.61)
			var blend := smoothstep(1450.,1550.,p.y)*(1.-smoothstep(2316.,2330.,p.y))
			rise *= lerpf(1.,smoothstep(14.,85.,across),blend)
		if p.x>6350. and p.x<7270. and id in MEDINA:
			var deck_y := lerpf(10.65,42.35,smoothstep(6350.,7180.,p.x))
			return lerpf(maxf(ground+rise,deck_y),ground+rise,smoothstep(7190.,7270.,p.x))
		if Clearance.JOINS.has(id): rise = Clearance.rise_at(p,id,rise)
		return ground+rise
	var deck := ground
	if elevated.has(id):
		var profile: Array = elevated[id]
		if profile[3]: return profile[4] if is_finite(profile[4]) else ground+5.65
		var a: Vector2 = profile[0]
		var b: Vector2 = profile[1]
		var t := clampf((p-a).dot(b-a)/a.distance_squared_to(b),0,1)
		# Keep both abutments flush and blend towards a level central deck.
		var chord := lerpf(terrain.call(a.x,a.y),terrain.call(b.x,b.y),t)
		var lift := minf(4.0,profile[2]*0.013)
		var crest := sin(PI*t)
		deck += maxf(0.0,chord+lift-ground)*crest*crest
	if approaches_90.has(id):
		var raise_by := 0.0
		for ramp in approaches_90[id]:
			var lift := float(ramp[1])-ground if is_finite(ramp[1]) else 5.65
			var distance := p.distance_to(ramp[0])
			if distance>=135: continue
			if ramp[2]:
				var nearest := float(by_id[id].width)*0.5+4.0
				distance = INF
				for edge in ramp[2]:
					var foot := Geometry2D.get_closest_point_to_segment(p,edge[0],edge[1])
					var lateral := p.distance_to(foot)
					if lateral<nearest:
						nearest = lateral
						distance = edge[2]+foot.distance_to(edge[0])
			raise_by = maxf(raise_by,lift*(1.0-smoothstep(ramp[3],135,distance)))
		return maxf(deck,ground+raise_by)
	return deck

# Close the open sides of raised highway approaches down to the terrain.
# Keep the bridge span clear for the roads below. Like the deck fascia,
# these concrete faces are visual details, separate from the road collider.
func _retaining_wall(a: Vector2, b: Vector2):
	var p := _xyz(a)
	var q := _xyz(b)
	var low := Vector3(a.x,terrain.call(a.x,a.y)-.25,a.y)
	var end := Vector3(b.x,terrain.call(b.x,b.y)-.25,b.y)
	if maxf(p.y-low.y,q.y-end.y)<.32: return
	var lip := Vector3.DOWN*.24
	_face(p,q,q+lip,p+lip,Color("b3ada1"))
	_face(p+lip,q+lip,end,low,Color("928a7a"))

# Geometry follows the two curved OSM links. Build a continuous wall mesh
# in the fixture batch with collision on both sides and on the soffit.
func _tunnel_span(way:Dictionary,a: Vector2,b: Vector2,n: Vector2,m: Vector2,width: float,station: float):
	var ceiling := Vector3.UP*4.85
	var concrete := Color("a39e92")
	var left := _xyz(a-n*width)
	var right := _xyz(a+n*width)
	var far_left := _xyz(b-m*width)
	var far_right := _xyz(b+m*width)
	for pair in [[left,far_left],[right,far_right]]:
		var p: Vector3 = pair[0]
		var q: Vector3 = pair[1]
		# Leave the ramp merge clear inside the Montlake lid.
		if way.get("covered",false) and _merge_opening(Vector2(p.x+q.x,p.z+q.z)*.5,way.id,not way.has("cut")): continue
		_face(p,q,q+ceiling,p+ceiling,concrete)
		barriers.append_array(PackedVector3Array([p,q,q+ceiling,p,q+ceiling,p+ceiling]))
		var inset := (left+right-p*2).normalized()*.035
		var stripe := Vector3.UP*1.16+inset
		_face(p+stripe,q+stripe,q+stripe+Vector3.UP*.19,p+stripe+Vector3.UP*.19,Color("d2b66b"))
	left += ceiling
	right += ceiling
	far_left += ceiling
	far_right += ceiling
	_face(left,right,far_right,far_left,Color("525455"))
	_face(left+Vector3.UP*.4,far_left+Vector3.UP*.4,far_right+Vector3.UP*.4,right+Vector3.UP*.4,concrete)
	barriers.append_array(PackedVector3Array([left,right,far_right,left,far_right,far_left]))
	if floori(station/13.)!=floori((station+a.distance_to(b))/13.):
		var light := (left+right)*.5-Vector3.UP*.12
		var across := Vector3(n.x,0,n.y)*1.3
		_shaft(light-across,light+across,.085,.085,Color("fff4cf"))

func _mercer_guide(r: Dictionary):
	var start := _v(r.points[0])
	var end := _v(r.points[-1])
	var forward := start.direction_to(end)
	var frame := _frame(start.lerp(end,.42),forward)
	frame.name = "Mercer_"+r.id
	var half := float(r.width)*.5
	var arms := half+1.65
	var steel := Color("777f81")
	for side in [-1,1]:
		_panel(frame,Vector3(side*arms,4.,0),Vector3(.22,8.,.22),steel)
	_panel(frame,Vector3(0,7.25,0),Vector3(arms*2,.34,.25),steel)
	var signs: Array
	match r.id:
		"22768205": signs = [["I-5  NORTH","Everett"],["I-5  SOUTH","Portland"]]
		"393047829": signs = [["Fairview Ave N","Left lanes"],["Mercer St","Seattle Center"]]
		"402084479": signs = [["I-5  SOUTH","Portland"]]
		_: signs = [["I-5  NORTH","Everett"]]
	var width := minf(7.,2.*half/signs.size()-.25)
	for i in signs.size():
		var x := (float(i)-(signs.size()-1)*.5)*(width+.24)
		_panel(frame,Vector3(x,7.1,.23),Vector3(width,2.45,.17),IVORY)
		_panel(frame,Vector3(x,7.1,.33),Vector3(width-.14,2.31,.06),Color("096344"))
		_label(frame,Vector3(x,7.56,.38),signs[i][0],.009,Color.WHITE)
		_label(frame,Vector3(x,6.78,.38),signs[i][1],.009,Color.WHITE)
		if r.id!="393047829":
			for side in [-1,1]:
				_panel(frame,Vector3(x+side*1.41,6.27,.39),Vector3(.085,.38,.05),IVORY)
				for direction in [-1,1]:
					_panel(frame,Vector3(x+side*1.41+.078*direction,6.14,.39),Vector3(.065,.24,.05),IVORY)
					frame.get_child(-1).rotation.z = -.78*direction

func _railing(a: Vector2,b: Vector2,n: Vector2,m: Vector2,w: float,has_walk: bool,station: float) -> void:
	var width := w+(1.68 if has_walk else 0.0)
	var p := _xyz(a+n*width)
	var q := _xyz(b+m*width)
	var up := Vector3.UP
	var steel := Color("394f50")
	var slab := Color("a69d90")
	_face(p-up*0.7,q-up*0.7,q+up*0.24,p+up*0.24,slab)
	barriers.append_array(PackedVector3Array([p,q,q+up*1.22,q+up*1.22,p+up*1.22,p]))
	_shaft(p+up*1.22,q+up*1.22,0.067,0.067,steel)
	_shaft(p+up*0.49,q+up*0.49,0.042,0.042,steel)
	_shaft(p,p+up*1.22,0.065,0.065,steel)
	if has_walk:
		for index in range(1,6):
			var s := p.lerp(q,index/6.0)
			_face(s+up*.30,s+up*1.22,s+up*1.22+q.direction_to(p)*.029,s+up*.30+q.direction_to(p)*.029,steel)
		if floori(station/32)!=floori((station+p.distance_to(q))/32):
			_shaft(p,p+up*4.9,0.105,0.065,steel)
			_shaft(p+up*4.9,p+up*5.35,0.17,0.24,Color("fff2bc"))
			_shaft(p+up*5.35,p+up*5.55,0.32,0.04,steel)

func signal_state(seconds: float, brooks: bool) -> String:
	# Approximate fixed phases. Two seconds all-red between conflicting greens.
	var t := fposmod(seconds + (0.0 if brooks else 25.0), 50.0)
	return "green" if t < 20.0 else ("yellow" if t < 23.0 else "red")

func _physics_process(delta: float) -> void:
	elapsed += delta
	_refresh()

func _refresh() -> void:
	for group in bulbs:
		var state := signal_state(elapsed, group)
		if current.get(group) == state:
			continue
		current[group] = state
		for lamp in bulbs[group]:
			lamp.visible = lamp.name == state

func _v(p: Array) -> Vector2:
	return Vector2(p[0], p[1])

func _xyz(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, deck_height(p,active_road) + lift, p.y)

func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / GRID).floor())

func _index(a: Vector2, b: Vector2, radius: float, id: String, adding: bool) -> void:
	var start := _cell(a.min(b) - Vector2.ONE * (radius + 2.0))
	var end := _cell(a.max(b) + Vector2.ONE * (radius + 2.0))
	for x in range(start.x, end.x + 1):
		for y in range(start.y, end.y + 1):
			var key := Vector2i(x, y)
			if adding:
				if not grid.has(key): grid[key] = []
				grid[key].append([a,b,radius,id])
			elif grid.has(key):
				grid[key] = grid[key].filter(func(entry): return entry[3] != id)
				if grid[key].is_empty(): grid.erase(key)

# A merging lane may share a name with the mainline. Keep barriers on
# stacked decks, but leave the opening clear where the pavements meet.
func _merge_opening(p: Vector2, id: String, motorway_only:=true) -> bool:
	for edge in grid.get(_cell(p), []):
		if edge[3] == id or (motorway_only and not by_id[edge[3]].tags.highway.begins_with("motorway")): continue
		var foot := Geometry2D.get_closest_point_to_segment(p,edge[0],edge[1])
		if p.distance_to(foot) < edge[2]+1.5 and absf(deck_height(p,id)-deck_height(p,edge[3])) < 1.5:
			return true
	return false

func _occupied(p: Vector2, id: String, gap := 0.5, lane_paint := false) -> bool:
	for s in grid.get(_cell(p), []):
		if s[3] == id: continue
		if lane_paint and by_id[s[3]].tags.highway in ["service","trunk_link","primary_link","secondary_link"]:
			continue
		if not id.is_empty() and not by_id[id].name.is_empty() and by_id[id].name == by_id[s[3]].name:
			continue
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, s[0], s[1])) < s[2] + gap:
			return true
	return false

func _pavement_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 4733
	noise.frequency = 0.13
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(512,512)
	image.generate_mipmaps()
	var texture := ImageTexture.create_from_image(image)
	for i in 4:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://pavement.gdshader")
		mat.set_shader_parameter("aggregate",texture)
		mat.set_shader_parameter("layer",i)
		pavement.append(mat)

func _quad(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	var height := 0.0
	if st == trails:
		height = -0.035
	elif st == paint:
		height = 0.026
	elif st == walks:
		height = 0.085
	st.set_color(color)
	var corner := 0
	for p in [a,b,c,c,d,a]:
		st.set_normal(Vector3.UP)
		st.set_uv(p)
		if st == asphalt:
			st.set_uv2(Vector2(lane_uv.x if corner in [0,1,5] else lane_uv.y,shoulder_uv.x if corner in [0,4,5] else shoulder_uv.y))
		elif st == trails:
			st.set_uv2(Vector2(lane_uv.x if corner in [0,1,5] else lane_uv.y,0))
		elif st == walks:
			st.set_uv2(Vector2(0 if corner in [0,1,5] else 1,walk_uv.x if corner in [0,4,5] else walk_uv.y))
		corner += 1
		st.add_vertex(_xyz(p,height))

func _stripe(a: Vector2, b: Vector2, width: float, c := IVORY) -> void:
	var side := (b-a).normalized().orthogonal() * width * 0.5
	_quad(paint, a+side, b+side, b-side, a-side, c)

func _finish(st: SurfaceTool, label: String, physical := false, global_batch := false) -> void:
	var arrays := st.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node := MeshInstance3D.new()
	node.name = label if batch==0 else "%s_%d" % [label,batch]
	# Culling is measured from the AABB center, including long rural OSM ways.
	var radius := mesh.get_aabb().size.length()*0.5
	node.visibility_range_end = maxf(radius+380.0,1200.0 if st == paint else 3500.0)
	node.visibility_range_end_margin = 60
	if global_batch: node.visibility_range_end = 0
	node.mesh = mesh
	node.material_override = pavement[3 if st==trails else (0 if st==asphalt else (1 if st==paint else 2))]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_attach(node)
	if physical:
		var body := StaticBody3D.new()
		body.set_meta("surface", "dirt" if st==trails else "asphalt")
		if st == walks: body.set_meta("sidewalk",true)
		var shape := CollisionShape3D.new()
		var tri := ConcavePolygonShape3D.new()
		var faces: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if st == asphalt:
			# One float32 step near Hamilton is ~8 mm. Grow faces in their
			# own plane to cover quantized Jolt edges, including lane seams.
			var overlap := 0.024 if absf(mesh.get_aabb().get_center().z) > 32000 else 0.008
			for i in range(0,faces.size(),3):
				var mid := (faces[i]+faces[i+1]+faces[i+2])/3
				for k in range(i,i+3):
					faces[k] += (faces[k]-mid)*overlap
		tri.set_faces(faces)
		tri.backface_collision = true
		shape.shape = tri
		body.add_child(shape)
		_attach(body)

func _finish_batch() -> void:
	_finish(asphalt,"Roads",true)
	_finish(trails,"Unpaved",true)
	_finish(walks,"Sidewalks",true)
	_finish(paint,"LanePaint")
	batch += 1
	for st in [asphalt,walks,paint,trails]:
		st.clear()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

# A motorway way may span kilometres. Resume at the next cross section,
# retaining dash phase and the exact miter coordinates at each junction.
var section := 1
var interval := 0
var phase_metres := 0.0
var cached_points := PackedVector2Array()
var cached_offsets := PackedVector2Array()

func _downtown(p: Vector2) -> bool:
	if missoula: return p.distance_to(Vector2(3380,-3840))<720
	return (region=="elko" and p.length()<950) or (region=="seattle" and p.length()<2400)

func _road(r: Dictionary, deadline := 0) -> bool:
	var freeway: bool = r.tags.highway in ["motorway","motorway_link"]
	var bridge := elevated.has(r.id)
	var surface: String = r.tags.get("surface","")
	var unpaved: bool = region=="elko" and not bridge and (surface in ["dirt","unpaved","gravel","compacted","ground","sand"] or (r.tags.highway=="track" and surface.is_empty()))
	active_road = r.id if region=="seattle" or bridge or r.has("lift") or approaches_90.has(r.id) else ""
	var downtown := _downtown(_v(r.points[0]))
	var half := float(r.width) / 2.0
	var refine:bool = region=="seattle" and r.id in ["244350707","565850369","178601460","6388279","8071891"]
	var lanes := int(r.lanes)
	var sidewalk: bool = r.tags.highway in ["trunk","primary","secondary","tertiary","residential"] and r.tags.get("sidewalk") != "no"
	if r.has("cut"): sidewalk = false
	var divided: bool = r.tags.highway in ["trunk","primary","motorway"] and lanes >= 2 and (int(r.backward)==0 or int(r.forward)==0)
	var major := lanes >= 3 or divided
	var highway: bool = r.tags.highway in ["trunk","primary"]
	var has_shoulder: bool = not r.has("east_shift") and (divided or freeway or (highway and r.tags.get("shoulder")=="yes"))
	var corridor: bool = freeway or highway and ("US 93" in r.tags.get("ref","") or "US 12" in r.tags.get("ref",""))
	if bridge and not freeway: sidewalk = true
	var dash := phase_metres
	var points := cached_points
	var offsets := cached_offsets
	if points.is_empty():
		if r.has("guide"): _mercer_guide(r)
		if r.id in ["1541091922","98239862"] and preload("res://places/geo.gd").private_approach(r):
			var start := _v(r.points[0])
			var forward := start.direction_to(_v(r.points[1]))
			var frame := _frame(start+forward*20.-forward.orthogonal()*(half+1.9),forward)
			frame.name = "PrivateAhead_"+r.id
			_pole(frame,0,2.4,.095)
			_panel(frame,Vector3(0,2.4,0),Vector3(2.45,.95,.09),Color("722a1e"))
			_label(frame,Vector3(0,2.4,.07),"PRIVATE ROAD\nAHEAD",.004,Color.WHITE)
		for point in r.points:
			var p := _v(point)
			if points.is_empty() or points[-1].distance_to(p) > 0.01:
				points.append(p)
		for i in points.size():
			var incoming := (points[i] - points[maxi(i-1,0)]).normalized()
			var outgoing := (points[mini(i+1,points.size()-1)] - points[i]).normalized()
			# Use the same cut at shared OSM way endpoints, including changes
			# in lane count. Otherwise even a small bend leaves triangular gaps.
			if i == 0 or i == points.size()-1:
				var at_start := i == 0
				var node: String = r.nodes[0 if at_start else -1]
				var tangent := outgoing if at_start else incoming
				for other in ends.get(node,[]):
					# A third slip road meets I-5 here. The two carriageway
					# segments must share the same miter across all four lanes.
					if node=="29484785" and other.id not in ["608025475","623957746"]: continue
					if other.id == r.id or other.name != r.name and not (other.highway and highway): continue
					var axis: Vector2 = other.direction
					if absf(axis.dot(tangent)) < .94: continue
					if axis.dot(tangent)<0: axis = -axis
					if at_start: incoming = axis
					else: outgoing = axis
					break
			var mid := (incoming + outgoing).normalized()
			offsets.append(-mid.orthogonal() / maxf(0.7,mid.dot(incoming if i else outgoing)))
	for i in range(section,points.size()):
		var start := points[i-1]
		var end := points[i]
		var length := start.distance_to(end)
		var count := ceili(length / (.65 if refine else STEP))
		for j in range(interval if i==section else 0,count):
			if deadline and Time.get_ticks_usec()>=deadline:
				section = i
				interval = j
				phase_metres = dash
				cached_points = points
				cached_offsets = offsets
				active_road = ""
				return false
			var t := float(j)/count
			var u := float(j+1)/count
			var a := start.lerp(end,t)
			var b := start.lerp(end,u)
			# The Bellevue underpass runs beside 114th on the same plane.
			# Keep the source nodes for routing, fit the bore between streets.
			if r.has("east_shift"):
				a.x += r.east_shift
				b.x += r.east_shift
			var n := offsets[i-1].lerp(offsets[i],t)
			var m := offsets[i-1].lerp(offsets[i],u)
			# North Higgins splits into two one-way approaches by the depot.
			# Match the five-lane seam, then converge to the mapped loop
			# width at the first Alder junction instead of leaving a dirt wedge.
			var depot: bool = missoula and r.id=="1246763545" and i==1
			if depot:
				var seam := offsets[0]*5.
				n = seam.lerp(offsets[1],t)
				m = seam.lerp(offsets[1],u)
			# Beartracks has a center buffer, with one through lane each way
			# continuing onto narrower two-lane approaches. Taper the buffer.
			var taper_a := 1.0
			var taper_b := 1.0
			if r.get("buffer",false):
				taper_a = smoothstep(0,38,minf(a.distance_to(points[0]),a.distance_to(points[-1])))
				taper_b = smoothstep(0,38,minf(b.distance_to(points[0]),b.distance_to(points[-1])))
				n *= (2.0+taper_a)/3.0
				m *= (2.0+taper_b)/3.0
			# Jolt quantizes triangle coordinates. Overlap split way ends
			# by a centimeter to keep wheel rays on asphalt at width changes.
			var pad := (end-start).normalized()*.025
			var lo := a-pad if i==1 and j==0 else a
			var hi := b+pad if i==points.size()-1 and j==count-1 else b
			var center := (a+b)*0.5
			# Narrow strips limit interpolation error on changes of grade.
			var parts := ceili(half*2.0/3.5) if not missoula or center.length()>700 else 1
			if refine: parts = ceili(half*2./.65)
			if depot: parts = 5
			for strip in parts:
				var left := half*(2.0*strip/parts-1.0)
				var right := half*(2.0*(strip+1)/parts-1.0)
				if unpaved:
					lane_uv = Vector2(left,right)
				elif major and (not missoula or center.length() > 21.0):
					lane_uv = Vector2((left+half)*lanes/(2*half),(right+half)*lanes/(2*half))
				_quad(trails if unpaved else asphalt,lo+n*left,hi+m*left,hi+m*right,lo+n*right,ROAD)
			lane_uv = Vector2(-1,-1)
			if unpaved:
				dash += length/count
				continue
			# Special cuts only apply to the curated Brooks junction.
			var central := center.length() if missoula else INF
			if region=="elko" and freeway and active_road:
				var edge := half+1.2
				if bridge:
					if i==1 and j==0 and not _occupied(a,r.id,1.):
						_retaining_wall(a-n*edge,a+n*edge)
					if i==points.size()-1 and j==count-1 and not _occupied(b,r.id,1.):
						_retaining_wall(b+m*edge,b-m*edge)
				else:
					_retaining_wall(a-n*edge,b-m*edge)
					_retaining_wall(b+m*edge,a+n*edge)
			if r.has("bore"):
				_tunnel_span(r,a,b,n,m,half+(1.2 if has_shoulder else 0.),dash)
			if bridge:
				var reach := half+(1.75 if sidewalk else (1.2 if has_shoulder else 0.0))
				_face(_xyz(a-n*reach,-0.64),_xyz(a+n*reach,-0.64),_xyz(b+m*reach,-0.64),_xyz(b-m*reach,-0.64),Color("818580"))
				if not freeway and floori(dash/38.0)!=floori((dash+length/count)/38.0) and not _occupied(a,r.id,2.0):
					var foot := Vector3(a.x,terrain.call(a.x,a.y),a.y)
					var pier := _xyz(a,-0.55)
					if pier.y>foot.y+0.35:
						_shaft(foot,pier,0.92,0.98,Color("998d80"))
						var axis := Vector3(n.x,0,n.y)
						_shaft(pier-axis*half,pier+axis*half,0.50,0.50,Color("999486"))
			# Use recorded shoulders where tagged. Divided sections use a
			# conservative inferred shoulder where the lane map is incomplete.
			if has_shoulder and central > 850.0:
				lane_uv = Vector2(-2,-3)
				shoulder_uv = Vector2(dash,dash+length/count)
				for side in [-1.0,1.0]:
					var w: float = side*half
					var shoulder: float = side*(half+1.2)
					_quad(asphalt,lo+n*w,hi+m*w,hi+m*shoulder,lo+n*shoulder,ROAD)
				lane_uv = Vector2(-1,-1)
				shoulder_uv = Vector2.ZERO
				if dash > 0.0 and floori(dash/48)!=floori((dash+length/count)/48):
					for k in [1,-1]:
						var post: Vector2 = center+n*(half+1.92)*k
						if not _occupied(post,"",1.7):
							_delineator(post,(b-a).normalized(),divided and k<0)
			var cross := not freeway and not bridge and (central < 21.0 or _occupied(center,r.id,0.5,true))
			if not cross and (major or corridor or r.tags.highway in ["secondary","primary","tertiary"]):
				for line in range(1,lanes):
					var offset := (float(line)/lanes*2-1)*half
					var yellow: bool = int(r.backward)>0 and int(r.forward)>0 and line in [int(r.backward),lanes-int(r.forward)]
					if yellow:
						if line == 2 and maxf(taper_a,taper_b) < 0.05: continue
						for k in [-0.13,0.13]:
							_stripe(a+n*(offset*taper_a+k),b+m*(offset*taper_b+k),0.115,YELLOW)
					elif fposmod(dash,9.0)<3.5 or central < 54.0:
						_stripe(a+n*offset,b+m*offset,0.14)
			if central>20.0:
				for sign_value in [-1,1]:
					var outside: Vector2 = center + (n+m)*0.5*sign_value*(half+0.55)
					if not bridge and not freeway and _occupied(outside,r.id): continue
					var side_a: Vector2 = n*sign_value
					var side_b: Vector2 = m*sign_value
					if (major or corridor or r.tags.highway.ends_with("_link")) and not cross:
						_stripe(a+side_a*(half-0.23),b+side_b*(half-0.23),0.13,YELLOW if divided and sign_value < 0 else IVORY)
					if bridge:
						var offset := half+(1.2 if has_shoulder and not sidewalk else 0.0)
						var rail := offset+(1.68 if sidewalk else 0.)
						if region!="seattle" or not _merge_opening(center+(side_a+side_b)*0.5*rail,r.id,false):
							_railing(a,b,side_a,side_b,offset,sidewalk,dash)
					if sidewalk and central > 27.0 and (not missoula or center.distance_to(Vector2(-3259,8869)) > 26) and (bridge or downtown or not highway or central<800 or r.tags.has("sidewalk") and r.tags.sidewalk != "no"):
						if depot:
							var curb_a := a+side_a*half
							var curb_b := b+side_b*half
							_curb(curb_a,curb_b,side_a.normalized(),side_b.normalized(),0,dash,length/count)
							walk_uv = Vector2(dash,dash+length/count)
							_quad(walks,curb_a,curb_b,curb_b+side_b.normalized()*1.75,curb_a+side_a.normalized()*1.75,WALK)
							continue
						if central < 450.0 or downtown and not bridge:
							_curb(a,b,side_a,side_b,half,dash,length/count)
							var shift := 0.0 if sign_value > 0 else 20.0
							if major and central>43.0 and floori((dash+shift)/40.0)!=floori((dash+shift+length/count)/40.0):
								_streetlight(center+side_a*(half+1.45),side_a)
						walk_uv = Vector2(dash,dash+length/count)
						_quad(walks,a+side_a*half,b+side_b*half,b+side_b*(half+1.75),a+side_a*(half+1.75),WALK)
			dash += length/count
	for node in r.get("stops",[]): _ramp_stop(r,node,half)
	active_road = ""
	section = 1
	interval = 0
	phase_metres = 0
	cached_points = PackedVector2Array()
	cached_offsets = PackedVector2Array()
	return true

# Small detail meshes share a single vertex-colored batch. Collidable streetlight
# shafts use simple cylinders, leaving the original road/sidewalk cuts intact.
func _face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	fixtures.set_color(tint)
	var normal := (d-a).cross(b-a).normalized()
	for p in [a,b,c,c,d,a]:
		fixtures.set_normal(normal)
		fixtures.add_vertex(p)

func _shaft(a: Vector3,b: Vector3,w: float,end_w: float,color: Color) -> void:
	var axis := a.direction_to(b)
	var radial := axis.cross(Vector3.UP if absf(axis.y)<0.92 else Vector3.BACK).normalized()
	for j in 8:
		var r := radial.rotated(axis,TAU*j/8)
		var s := radial.rotated(axis,TAU*(j+1)/8)
		_face(a+r*w,b+r*end_w,b+s*end_w,a+s*w,color)

func _streetlight(site: Vector2,outside: Vector2) -> void:
	for other in light_sites:
		if site.distance_squared_to(other)<32.0*32.0: return
	if _occupied(site,"",0.84): return
	light_sites.append(site)
	members.lights.append(site)
	var base := _xyz(site)
	var inward := -Vector3(outside.x,0,outside.y).normalized()
	var up := Vector3.UP
	var crown := base + up*9.7
	_shaft(base,base+up*0.26,0.29,0.26,Color("8b8781"))
	_shaft(base+up*0.26,base+up*0.58,0.235,0.18,Color("464d50"))
	_shaft(base+up*0.58,crown,0.15,0.072,Color("808586"))
	var elbow := crown+inward*0.93+up*0.71
	var tip := crown+inward*2.65+up*0.84
	_shaft(crown,elbow,0.077,0.07,STEEL)
	_shaft(elbow,tip,0.07,0.062,STEEL)
	_shaft(crown-up*0.93,elbow,0.034,0.034,STEEL)
	_shaft(tip,tip+inward*0.79,0.16,0.22,Color("595f64"))
	var edge := inward.cross(up)*0.16
	var lens := tip+inward*0.43-up*0.20
	lamp_heads[site] = lens
	var reach := inward*0.35
	_face(lens-edge-reach,lens+edge-reach,lens+edge+reach,lens-edge+reach,Color("dfdfce"))
	var body := StaticBody3D.new()
	body.name = "Streetlight"
	var collision := CollisionShape3D.new()
	var shaft := CylinderShape3D.new()
	shaft.height = 9.7
	shaft.radius = 0.15
	collision.shape = shaft
	body.add_child(collision)
	body.position = base+up*4.85
	_attach(body)

func _curb(a: Vector2,b: Vector2,n: Vector2,m: Vector2,offset: float,start: float,length: float) -> void:
	var inner_a := _xyz(a+n*offset,0.084)
	var inner_b := _xyz(b+m*offset,0.084)
	var bottom := Vector3.DOWN*0.175
	_face(inner_a,inner_b,inner_b+bottom,inner_a+bottom,Color("787675"))
	var outer_a := _xyz(a+n*(offset+1.75),0.084)
	var outer_b := _xyz(b+m*(offset+1.75),0.084)
	_face(outer_b,outer_a,outer_a+bottom,outer_b+bottom,Color("777572"))
	var lip_a := _xyz(a+n*(offset-0.11),0.004)
	var lip_b := _xyz(b+m*(offset-0.11),0.004)
	_face(inner_a,inner_b,lip_b,lip_a,Color("a59f97"))
	if floori(start/37.0)!=floori((start+length)/37.0) and length>1.1:
		var center := (lip_a+lip_b)*0.5+Vector3.UP*0.006
		var right := Vector3(n.x,0,n.y)*0.11
		var along := lip_a.direction_to(lip_b)
		_face(center-along*0.46-right,center+along*0.46-right,center+along*0.46,center-along*0.46,BLACK)
		for i in 10:
			var p := center+along*(i*0.09-0.41)+Vector3.UP*0.005
			_face(p-right,p+along*0.026-right,p+along*0.026,p,STEEL)

# OSM 810897580 spans Reserve diagonally. DJ&A lists a 190 ft steel arch
# and 707 ft including approaches. Elevation, finish and rail details inferred.
# https://www.djanda.com/project/south-reserve-pedestrian-crossing/
func _bitterroot_crossing() -> void:
	var center := Vector2(-4.3,-196.47)
	var east := Vector2(54.4,-29.64).normalized()
	var right := -east.orthogonal()
	var across := Vector3(right.x,0,right.y)
	var up := Vector3.UP
	var girder := Color("734b38")
	var steel := Color("774735")
	var rail := Color("4a4140")
	var slab := Color("bcb5a4")
	var deck := PackedVector3Array()
	var deck_faces := PackedVector3Array()
	for i in range(-54,55):
		var station := i * 2.0
		var rise := 7.45 * (1.0-smoothstep(31,108,absf(station)))
		var p := _xyz(center+east*station, rise+0.05)
		deck.append(p)
		if i == -54: continue
		var q := deck[-2]
		var edge := across*2.05
		_face(q-edge,p-edge,p+edge,q+edge,slab)
		deck_faces.append_array(PackedVector3Array([q-edge,p-edge,p+edge,p+edge,q+edge,q-edge]))
		_face(q-edge-up*0.32,q+edge-up*0.32,p+edge-up*0.32,p-edge-up*0.32,STEEL)
		for k in [-1.0,1.0]:
			var outer: Vector3 = edge*k
			var a := q+outer
			var b := p+outer
			_face(a,b,b-up*0.47,a-up*0.47,girder)
			_face(a-up*0.035,b-up*0.035,b+up*0.1,a+up*0.1,slab)
			_shaft(a,a+up*1.4,0.046,0.046,rail)
			_shaft(a+up*1.4,b+up*1.4,0.065,0.065,rail)
			for h in [0.44,0.94]:
				var shift: Vector3 = up*h
				_shaft(a+shift,b+shift,0.022,0.022,rail)
		if i%2 == 0 and abs(i)<17:
			_shaft(p-edge-up*0.49,p+edge-up*0.49,0.17,0.17,girder)
	var bridge := StaticBody3D.new()
	bridge.name = "BitterrootTrailBridge"
	var collision := CollisionShape3D.new()
	var surface := ConcavePolygonShape3D.new()
	surface.set_faces(deck_faces)
	surface.backface_collision = true
	collision.shape = surface
	bridge.add_child(collision)
	_attach(bridge)
	# A pair of tied arches and closely spaced hangers.
	for k in [-1.0,1.0]:
		var last := Vector3.ZERO
		for i in 41:
			var u := float(i)/40
			var base: Vector3 = _xyz(center+east*(u*58-29),7.40) + across*k*2.38
			var top: Vector3 = base+up*(u*(1-u)*49.6-7.15)
			if i:
				_shaft(last,top,0.35,0.35,steel)
			if i%2 == 0 and i>0 and i<40:
				_shaft(base,top,0.092,0.092,rail)
				_shaft(base,base-across*k*0.48,0.13,0.13,girder)
				if i>=12 and i<=28:
					var near := base+up*3.65
					var far: Vector3 = near-across*k*4.76
					_shaft(near,top,0.115,0.115,steel)
					if k>0:
						_shaft(near,far,0.105,0.105,steel)
					if i>12:
						var back := Vector3(east.x,0,east.y)*2.90
						_shaft(near,far-back,0.055,0.055,steel)
						_shaft(base,near-back,0.082,0.082,girder)
						if k>0:
							_face(near,far,far-back,near-back,Color("b4ac99"))
			last = top
	for station in [-69,-49,-29,29,49,69]:
		var site: Vector2 = center+east*station
		var height := 7.45 * (1.0-smoothstep(31,108,absf(station)))
		if _occupied(site,"",1.1): continue
		var p := _xyz(site)
		_shaft(p-up*0.2,p+up*(height-0.42),0.77,0.77,slab)
		_shaft(p+up*(height-0.78)-across*2.42,p+up*(height-0.78)+across*2.42,0.45,0.45,slab)
		var pier := StaticBody3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.77
		shape.height = height
		var col := CollisionShape3D.new()
		col.shape = shape
		pier.position = p+up*height*0.5
		pier.name = "TrailPier"
		pier.add_child(col)
		_attach(pier)

func _finish_fixtures() -> void:
	if not barriers.is_empty():
		var wall := StaticBody3D.new()
		wall.name = "Guardrails_%d" % batch
		var collision := CollisionShape3D.new()
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(barriers)
		shape.backface_collision = true
		barriers.clear()
		collision.shape = shape
		wall.add_child(collision)
		_attach(wall)
	var arrays := fixtures.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null: return
	var visual := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.79
	visual.name = "CurbAndLighting_%d" % batch
	visual.mesh = mesh
	visual.material_override = mat
	visual.visibility_range_end = maxf(1400,mesh.get_aabb().size.length()*0.5+240)
	_attach(visual)
	fixtures.clear()
	fixtures.begin(Mesh.PRIMITIVE_TRIANGLES)

func _delineator(at: Vector2, forward: Vector2, amber: bool) -> void:
	var base := _xyz(at,-0.12)
	var up := Vector3.UP
	var side := Vector3(-forward.y,0,forward.x)*0.057
	_face(base-side,base+side,base+side+up,base-side+up,Color("e4e1cf"))
	_face(base-side+up,base+side+up,base+side+up*1.23,base-side+up*1.23,BLACK)
	var mid := base+up*1.13
	_shaft(mid-up*0.055,mid+up*0.055,0.043,0.043,YELLOW if amber else IVORY)

func _direction_sign(id: String, distance: float, reverse: bool, lines: Array) -> void:
	if not by_id.has(id): return
	var road: Dictionary = by_id[id]
	var path := Curve2D.new()
	var pts: Array = road.points.duplicate()
	if reverse: pts.reverse()
	for p in pts: path.add_point(_v(p))
	for trial in range(0,90,3):
		var station := distance+trial if distance>0 else path.get_baked_length()+distance-trial
		if station<3.0 or station>path.get_baked_length()-3: continue
		var forward := path.sample_baked(station-2).direction_to(path.sample_baked(station+2))
		var right := -forward.orthogonal()
		var site := path.sample_baked(station)+right*(float(road.width)*0.5+5.5)
		if _occupied(site,"",3.25): continue
		var key := _block(site)
		if not sign_blocks.has(key): sign_blocks[key] = []
		sign_blocks[key].append([site,forward,id,lines])
		sign_sites.append(site)
		return

# OSM exit names and numbers identify the destination. Placement and layout
# are inferred. Index every motorway node, including merges inside a long way.
func _interstate_signs() -> void:
	var previous := sign_blocks
	sign_blocks = {}
	sign_sites.clear()
	var incoming := {}
	var exits := []
	for road in by_id.values():
		if road.tags.highway=="motorway":
			for i in range(1,road.nodes.size()):
				incoming[road.nodes[i]] = [road,i]
		elif road.tags.highway=="motorway_link" and road.tags.has("junction:ref"):
			exits.append(road.id)
	exits.sort()
	for id in exits:
		var ramp: Dictionary = by_id[id]
		var node: String = ramp.nodes[0]
		if not incoming.has(node): continue
		var path := Curve2D.new()
		var seen := {}
		var width: float = incoming[node][0].width
		# Trace the mainline backward across OSM way splits.
		while incoming.has(node) and not seen.has(node):
			seen[node] = true
			var road: Dictionary = incoming[node][0]
			var idx: int = incoming[node][1]
			if not path.point_count: path.add_point(_v(road.points[idx]))
			path.add_point(_v(road.points[idx-1]))
			node = road.nodes[idx-1]
			if path.get_baked_length()>230.0: break
		var number: String = ramp.tags["junction:ref"]
		var title: String = ramp.tags.get("destination",ramp.tags.get("destination:ref",""))
		if title.is_empty(): continue
		for dist in range(105,218,7):
			if dist+2 > path.get_baked_length(): break
			var at := path.sample_baked(dist)
			var dir := path.sample_baked(dist+2).direction_to(path.sample_baked(dist-2))
			var site := at-dir.orthogonal()*(width*.5+5.6)
			if _occupied(site,"",3.8): continue
			if sign_sites.any(func(p): return p.distance_squared_to(site)<45*45): continue
			var key := _block(site)
			if not sign_blocks.has(key): sign_blocks[key] = []
			var through := "I-80 EAST" if dir.x>=0 else "I-80 WEST"
			var lines := [[through,0],[title.to_upper().replace(";"," / "),-1],number]
			sign_blocks[key].append([site,dir,id,lines])
			sign_sites.append(site)
			break
	_posted_limits("I 80")
	# Rebuild changed sign cells only. Unloading the last owning road must
	# retire its posts and collision as well as its lettering.
	for key in previous.keys()+sign_blocks.keys():
		if previous.get(key)!=sign_blocks.get(key): _dirty_block(key)

func _render_sign(site: Vector2,forward: Vector2,id: String,lines: Array) -> void:
	var frame := _frame(site,forward)
	frame.name = "Direction_"+id
	for x in [-1.58,1.58]:
		_pole(frame,x,3.3,0.14)
	_panel(frame,Vector3(0,3,0),Vector3(5.80,2.14,0.14),STEEL)
	_panel(frame,Vector3(0,3,0.08),Vector3(5.75,2.10,0.03),IVORY)
	_panel(frame,Vector3(0,3,0.11),Vector3(5.63,1.98,0.04),Color("0b5c40"))
	if lines.size()>2:
		_panel(frame,Vector3(1.38,4.46,0),Vector3(3.02,.83,.14),IVORY)
		_panel(frame,Vector3(1.38,4.46,.09),Vector3(2.92,.73,.08),Color("0b5c40"))
		_label(frame,Vector3(1.38,4.46,.15),"EXIT "+lines[2],.0072,Color.WHITE)
	for i in 2:
		var y := 3.46-0.92*i
		var scale := minf(.0084,.108/lines[i][0].length())
		_label(frame,Vector3(0.33,y,0.15),lines[i][0],scale,Color.WHITE)
		var arrow := Node3D.new()
		frame.add_child(arrow)
		arrow.position = Vector3(-2.2,y,0.16)
		arrow.rotation.z = float(lines[i][1])*PI/2
		_panel(arrow,Vector3.ZERO,Vector3(0.1,0.55,0.025),IVORY)
		for k in [-1,1]:
			_panel(arrow,Vector3(k*0.10,0.18,0),Vector3(0.1,0.32,0.03),IVORY)
			arrow.get_child(-1).rotation.z = k*PI/4

# Stop nodes on one-way ramps belong to the way's streamed render block.
func _ramp_stop(road: Dictionary, node: String, half: float) -> void:
	var i: int = road.nodes.find(node)
	if i<1: return
	var base := _v(road.points[i])
	var forward := _v(road.points[i-1]).direction_to(base)
	var right := -forward.orthogonal()
	_stripe(base-right*(half-.15),base+right*(half-.15),.38)
	var offset := _pole_offset(base,right,half)
	if not is_finite(offset): return
	var frame := _frame(base+right*offset,forward)
	frame.name = "Stop_"+node
	_pole(frame,0,2.25,.085)
	for layer in 2:
		var disc := CylinderMesh.new()
		disc.radial_segments = 8
		disc.height = .035
		disc.top_radius = .52-.04*layer
		disc.bottom_radius = disc.top_radius
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.WHITE if layer==0 else Color("b51619")
		disc.material = mat
		var plate := MeshInstance3D.new()
		plate.mesh = disc
		plate.basis = Basis(Vector3.BACK,PI/8)*Basis(Vector3.RIGHT,PI/2)
		plate.position = Vector3(0,2.25,.06+.04*layer)
		frame.add_child(plate)
	_label(frame,Vector3(0,2.25,.13),"STOP",.0038,Color.WHITE)

func _limit_sign(post: Node3D, speed: String) -> void:
	_pole(post,0,2.4,0.12)
	_panel(post,Vector3(0,2.25,0),Vector3(1.0,1.38,0.09),BLACK)
	_panel(post,Vector3(0,2.25,0.05),Vector3(0.94,1.32,0.03),IVORY)
	_label(post,Vector3(0,2.59,0.08),"SPEED\nLIMIT",0.0036,BLACK)
	_label(post,Vector3(0,1.98,0.08),speed.trim_suffix(" mph"),0.009,BLACK)

func _posted_limits(route := "US 93") -> void:
	# Place a sign only on roads where the tag changes from a known speed.
	for r in by_id.values():
		var speed: String = r.tags.get("maxspeed","")
		if not route in r.tags.get("ref","") or not speed.ends_with(" mph"): continue
		if r.tags.has("maxspeed:conditional"): continue
		for direction in [0,-1]:
			if direction == -1 and not r.backward: continue
			var different := false
			for link in ends.get(r.nodes[direction],[]):
				if link.id == r.id: continue
				var t: Dictionary = by_id[link.id].tags
				if route in t.get("ref","") and t.has("maxspeed") and t.maxspeed != speed:
					different = true
			if not different: continue
			var path := Curve2D.new()
			for i in r.points.size():
				path.add_point(_v(r.points[i if direction==0 else -1-i]))
			for dist in [18.0,27.0,36.0,45.0]:
				if dist+2 > path.get_baked_length(): break
				var forward := path.sample_baked(dist-2).direction_to(path.sample_baked(dist+2))
				var site: Vector2 = path.sample_baked(dist) - forward.orthogonal()*(float(r.width)*0.5+2.8)
				if _occupied(site,"",2.6): continue
				if sign_sites.any(func(p): return p.distance_squared_to(site)<24*24): continue
				var key := _block(site)
				if not sign_blocks.has(key): sign_blocks[key] = []
				sign_blocks[key].append([site,forward,speed])
				sign_sites.append(site)
				break

func _corridor_signs() -> void:
	# Direction and route numbers follow OSM connections. Sign layouts and
	# offsets are simulated. Positive arrow angles turn to the driver's left.
	_direction_sign("495921975",-50,false,[["US 93 SOUTH",0],["US 12 WEST",-1]])
	_direction_sign("1293559305",-46,true,[["US 93 NORTH",0],["US 12 WEST",1]])
	_direction_sign("1379168772",-100,false,[["US 93 NORTH",1],["US 93 SOUTH",-1]])
	_direction_sign("1379416928",180,false,[["LOLO",0],["US 12 / 93",0]])
	_direction_sign("1293559298",-210,true,[["MISSOULA",0],["US 93 NORTH",0]])

func _pole_offset(base: Vector2, right: Vector2, half: float) -> float:
	var offset := half + 1.0
	# Test every carriageway, even when both sides share a road name.
	# Reserve at least the full 1.2 m paved shoulder plus shaft clearance.
	while offset <= half+16.0:
		if not _occupied(base+right*offset,"",1.95): return offset
		offset += 0.25
	# Do not install a mast when the arm cannot reach a clear site.
	return INF

func _pole(frame: Node3D, x: float, height: float, width: float) -> void:
	var center := Vector3(x,height*0.5,0)
	var size := Vector3(width,height,width)
	_panel(frame,center,size,STEEL)
	var post := StaticBody3D.new()
	post.name = "Pole"
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	post.position = center
	post.add_child(collision)
	frame.add_child(post)

func _panel(parent: Node3D, p: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	box.material = mat
	var panel := MeshInstance3D.new()
	panel.mesh = box
	panel.position = p
	parent.add_child(panel)

func _label(parent: Node3D, p: Vector3, words: String, pixel: float, tint: Color) -> void:
	var label := Label3D.new()
	label.text = words
	label.font_size = 64
	label.pixel_size = pixel
	label.modulate = tint
	label.outline_size = 0
	label.double_sided = false
	label.position = p
	parent.add_child(label)

func _frame(p: Vector2, forward: Vector2) -> Node3D:
	var frame := Node3D.new()
	frame.position = _xyz(p)
	frame.basis = Basis.looking_at(Vector3(forward.x,0,forward.y))
	_attach(frame)
	return frame

func _head(frame: Node3D, x: float, group: bool) -> void:
	var assembly := Node3D.new()
	frame.add_child(assembly)
	assembly.position = Vector3(x,5.95,0.08)
	_panel(assembly, Vector3.ZERO, Vector3(0.78,1.77,0.30), Color("e0af4a"))
	_panel(assembly, Vector3(0,0,0.14), Vector3(0.68,1.69,0.08), BLACK)
	for index in 3:
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.245
		mesh.bottom_radius = 0.245
		mesh.height = 0.06
		var lamp := MeshInstance3D.new()
		lamp.name = LIGHTS[index]
		lamp.mesh = mesh
		lamp.rotation.x = PI/2
		lamp.position = Vector3(0,0.54*(1-index),0.21)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = LENS[index]
		mat.emission_enabled = true
		mat.emission = LENS[index]
		mat.emission_energy_multiplier = 3.0
		mesh.material = mat
		if missoula and frame.position.length() < 100.0:
			var dark := CylinderMesh.new()
			dark.top_radius = 0.249
			dark.bottom_radius = 0.249
			dark.height = 0.032
			var socket := MeshInstance3D.new()
			socket.mesh = dark
			socket.rotation.x = PI/2
			socket.position = lamp.position - Vector3.BACK*0.016
			var lens := StandardMaterial3D.new()
			lens.albedo_color = Color("101619")
			socket.material_override = lens
			assembly.add_child(socket)
			_panel(assembly,lamp.position+Vector3(0,0.25,0.11),Vector3(0.5,0.024,0.28),BLACK)
		assembly.add_child(lamp)
		bulbs[group].append(lamp)
		members.lamps.append([group,lamp])

func _arrow(p: Vector2, f: Vector2, turn: String) -> void:
	var r := -f.orthogonal()
	var d := f
	if turn.contains("left"):
		d = -r
	elif turn.contains("right"):
		d = r
	var shoulder := p+f*0.65
	_stripe(p-f*1.75,shoulder,0.32)
	var tip := shoulder+d*1.20
	_stripe(shoulder,tip,0.32)
	var edge := d.orthogonal()*0.56
	_quad(paint,tip-d*0.88+edge,tip+d*0.07,tip-d*0.88-edge,tip-d*0.66,IVORY)

func _approach(r: Dictionary, is_forward: bool) -> void:
	var outer := _v(r.points[0] if is_forward else r.points[-1])
	var f := -outer.normalized()
	var right := -f.orthogonal()
	var brooks: bool = "Brooks" in r.name
	var half := float(r.width)*0.5
	var width := float(r.width)/float(r.lanes)
	var inbound := int(r.forward if is_forward else r.backward)
	var first := half-inbound*width
	var movements: PackedStringArray = r.tags.get("turn:lanes:forward" if is_forward else "turn:lanes:backward","").split("|")
	# Crosswalk and stop bar are inferred, spaced beyond the oblique intersection.
	for i in range(floori(half*2.0)):
		var center := -f*18.4 + right*(i+0.5-half)
		_stripe(center-f*1.18,center+f*1.18,0.50)
	var stop := -f*20.6
	_stripe(stop+right*(first+0.24),stop+right*(half-0.35),0.43)
	for i in inbound:
		var offset := first + width*(i+0.5)
		_arrow(-f*28.0+right*offset,f,movements[i] if i < movements.size() else "through")
	# Mount one head per incoming lane on a mast across the junction.
	var pole := _pole_offset(f*21.0,right,half)
	if not is_finite(pole): return
	var arm := _frame(f*21.0,f)
	_pole(arm,pole,6.9,0.22)
	_panel(arm,Vector3((pole+first)*0.5,6.6,0),Vector3(pole-first+0.2,0.20,0.2),STEEL)
	for i in inbound:
		_head(arm,first+width*(i+0.5),brooks)
	var sign := Vector3((first+half)*0.5,7.25,0)
	_panel(arm,sign,Vector3(6.0,1.12,0.16),STEEL)
	_panel(arm,sign+Vector3.BACK*0.09,Vector3(5.90,1.02,0.05),Color("126448"))
	_label(arm,sign+Vector3.BACK*0.14,"S Reserve St" if brooks else "Brooks St",0.012,Color.WHITE)
	var speed: String = r.tags.get("maxspeed","")
	if speed.ends_with(" mph"):
		var site := _pole_offset(-f*68.0,right,half)
		if is_finite(site): _limit_sign(_frame(-f*68.0+right*site,f),speed)
	approaches.append({"id":r.id,"brooks":brooks,"stop":stop,"lanes":inbound})

func _neighborhood_signal(junction: Dictionary) -> void:
	var origin := _v(junction.point)
	if missoula and origin.length() < 1.0: return
	for id in junction.roads:
		if not by_id.has(id): continue
		var r: Dictionary = by_id[id]
		var i: int = r.nodes.find(junction.id)
		if i < 0: continue
		for step in [-1,1]:
			var neighbor: int = i + step
			if neighbor < 0 or neighbor >= r.points.size(): continue
			var lanes := int(r.forward if step < 0 else r.backward)
			if lanes <= 0: continue
			var f := (origin - _v(r.points[neighbor])).normalized()
			var right := -f.orthogonal()
			var half := float(r.width)*0.5
			var base := origin-f*14.0
			var pole := _pole_offset(base,right,half)
			if not is_finite(pole): continue
			var post := _frame(base,f)
			_pole(post,pole,6.9,0.21)
			var first: float = half - lanes*float(r.width)/r.lanes
			_panel(post,Vector3((pole+first)*0.5,6.6,0),Vector3(pole-first+0.2,0.2,0.2),STEEL)
			_head(post,(half+first)*0.5,absf(f.x) > absf(f.y))
			if _downtown(origin):
				# Cross streets are named by the intersecting OSM way.
				for other in junction.roads:
					if not by_id.has(other): continue
					var street: String = by_id[other].name
					if street.is_empty() or street==r.name or by_id[other].tags.highway=="service": continue
					var label := street.replace(" Avenue"," Ave").replace(" Street"," St")
					var sign := Vector3(pole-2.3,7.08,0)
					_panel(post,sign,Vector3(4.6,0.90,0.13),Color("0b5440"))
					_label(post,sign+Vector3.BACK*.09,label,minf(.009,.12/label.length()),Color.WHITE)
					break
				for stripe in range(floori(half*2)):
					var at := base+f*1.5+right*(stripe+0.5-half)
					_stripe(at-f,at+f,.38)
			var stop := base-f*2.0
			_stripe(stop+right*(first+0.25),stop+right*(half-0.35),0.43)

func _turn_pavement(key: Vector2i) -> void:
	for center in merges.get(key,[]):
		_quad(asphalt,center+Vector2(-4,-4),center+Vector2(4,-4),center+Vector2(4,4),center+Vector2(-4,4),ROAD)
	for c in turns.get(key,[]):
		var hub: Vector2 = hubs[c.junction]
		var prev := Vector2.ZERO
		for i in c.points.size():
			var p := _v(c.points[i])
			var tangent := _v(c.points[mini(i+1,c.points.size()-1)]) - _v(c.points[maxi(i-1,0)])
			var edge := p-tangent.normalized().orthogonal()*1.85
			if i > 0:
				_quad(asphalt,prev,edge,hub.lerp(edge,0.45),hub.lerp(prev,0.45),ROAD)
			prev = edge

# Packs contain whole ways, repeated across every slice they intersect.
# Runtime meshes belong to the first-point block, independently of which
# slice supplied them. Change packs on the main thread before update_focus.
var chunks := {}
var road_refs := {}
var signal_refs := {}
var base_approaches := {}

func _index_way(r: Dictionary, adding: bool) -> void:
	if r.get("covered",false):
		var mouth := _v(r.points[0])
		if adding: open_portals[mouth] = true
		else: open_portals.erase(mouth)
	if adding: by_id[r.id] = r
	else: by_id.erase(r.id)
	for k in [0,-1]:
		var node: String = r.nodes[k]
		if adding:
			var axis := (_v(r.points[k])-_v(r.points[1 if k==0 else -2])).normalized()
			if not ends.has(node): ends[node] = []
			ends[node].append({"id":r.id,"name":r.name,"direction":axis,"highway":r.tags.highway in ["trunk","primary"]})
		elif ends.has(node):
			ends[node] = ends[node].filter(func(link): return link.id != r.id)
			if ends[node].is_empty(): ends.erase(node)
	for i in range(1,r.points.size()):
		_index(_v(r.points[i-1]),_v(r.points[i]),r.width*0.5,r.id,adding)
	_queue_road(r,adding)

func _dirty_block(key: Vector2i) -> void:
	# Flush an interrupted generation pass before mutating its way list.
	if loading and loading_key == key: _load(key)
	if active_cells.has(key): _evict(key)
	pending.erase(key)

func _change_chunk(data: Dictionary, adding: bool) -> void:
	var changed := {}
	var junctions := {}
	for r in data.get("roads",[]):
		if by_id.has(r.id) and not road_refs.has(r.id): continue
		var count: int = road_refs.get(r.id,0)
		if adding:
			road_refs[r.id] = count+1
			if count: continue
		else:
			if count > 1:
				road_refs[r.id] = count-1
				continue
			road_refs.erase(r.id)
		changed[r.id] = r if adding else by_id[r.id]
	for j in data.get("junctions",[]):
		if not j.signal: continue
		var key := _block(_v(j.point))
		var count: int = signal_refs.get(j.id,0)
		if adding:
			if not count and signal_blocks.get(key,[]).any(func(other): return other.id==j.id): continue
			signal_refs[j.id] = count+1
			if count: continue
		else:
			if not count: continue
			if count > 1:
				signal_refs[j.id] = count-1
				continue
			signal_refs.erase(j.id)
		junctions[j.id] = j
		_dirty_block(key)
	if changed:
		# Recut shared endpoints and refresh lights depending on these ways.
		for r in changed.values():
			_dirty_block(_block(_v(r.points[0])))
			for side in [0,-1]:
				for link in ends.get(r.nodes[side],[]):
					_dirty_block(_block(_v(by_id[link.id].points[0])))
		for key in signal_blocks:
			for j in signal_blocks[key]:
				if j.roads.any(func(id): return changed.has(id)):
					_dirty_block(key)
					break
		for r in changed.values():
			_index_way(r,adding)
			if not adding: elevated.erase(r.id)
		# A ramp or its adjoining bridge may arrive first. Resolve the
		# complete active graph so release order cannot leave a raised ramp.
		var old := approaches_90
		approaches_90 = base_approaches.duplicate(true)
		for id in road_refs:
			var previous = elevated.get(id)
			_profile(by_id[id])
			if previous != elevated.get(id):
				_dirty_block(_block(_v(by_id[id].points[0])))
		for id in old.keys()+approaches_90.keys():
			if by_id.has(id) and old.get(id) != approaches_90.get(id):
				_dirty_block(_block(_v(by_id[id].points[0])))
		if region=="elko": _interstate_signs()
	for j in junctions.values():
		var key := _block(_v(j.point))
		if adding:
			if not signal_blocks.has(key): signal_blocks[key] = []
			signal_blocks[key].append(j)
		else:
			signal_blocks[key] = signal_blocks[key].filter(func(other): return other.id!=j.id)
			if signal_blocks[key].is_empty(): signal_blocks.erase(key)

func inject_chunk(id: String, data: Dictionary) -> bool:
	if chunks.has(id): return false
	chunks[id] = {"roads":data.get("roads",[]),"junctions":data.get("junctions",[])}
	_change_chunk(chunks[id],true)
	return true

func retire_chunk(id: String) -> bool:
	if not chunks.has(id): return false
	_change_chunk(chunks[id],false)
	chunks.erase(id)
	return true

func build(data: Dictionary, height: Callable) -> void:
	region = data.get("region","missoula_lolo")
	missoula = region=="missoula_lolo"
	terrain = height
	_pavement_materials()
	fixtures.begin(Mesh.PRIMITIVE_TRIANGLES)
	bulbs = {true:[],false:[]}
	for st in [asphalt,paint,walks,trails]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in data.roads:
		_index_way(r,true)
		if missoula and ("Brooks" in r.name or "Reserve" in r.name) and minf(_v(r.points[0]).length(),_v(r.points[-1]).length())<0.5:
			approaches_map.append(r)
	for i in range(int(data.get("resident_road_count",0)),data.roads.size()): _profile(data.roads[i])
	base_approaches = approaches_90.duplicate(true)
	hubs = {data.origin.id:Vector2.ZERO} if missoula else {}
	for junction in data.junctions:
		var p := _v(junction.point)
		var key := _block(p)
		if missoula and junction.id == "44806155": hubs[junction.id] = p
		if junction.signal:
			if not signal_blocks.has(key): signal_blocks[key] = []
			signal_blocks[key].append(junction)
		var branches := 0
		for link in ends.get(junction.id,[]):
			if link.highway: branches += 1
		if branches == 3:
			if not merges.has(key): merges[key] = []
			merges[key].append(p)
	for c in data.connectors:
		if hubs.has(c.junction) and c.turn == "right":
			var key := _block(hubs[c.junction])
			if not turns.has(key): turns[key] = []
			turns[key].append(c)
	if missoula:
		_corridor_signs()
		_posted_limits()
	elif region=="elko": _interstate_signs()
	if data.has("rivers"):
		var river := preload("res://river.gd").new()
		river.name = "RiverNetwork"
		add_child(river)
		river.build(data.rivers,terrain,pavement[0].get_shader_parameter("aggregate"))
