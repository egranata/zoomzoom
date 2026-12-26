extends SceneTree

const Geo=preload("res://places/geo.gd")
const Graph=preload("res://traffic/lanes.gd")
# Manual transcription of turn markings. Each tuple states outgoing approach
# and lane indices in left-to-right order, independently of connector routing.
const APPROACH=["1379416931","1451428784","812640086","96032045"]
const LEGAL=[
	[[2,0],[2,1],[1,0],[1,1]],
	[[3,0],[0,0],[0,1],[2,1]],
	[[1,0],[3,0],[0,0],[0,1]],
	[[0,0],[2,0],[2,1],[1,1]]]
var errors:=0
var probes:=0
var missed:=0
var game
var graph=Graph.new()

func check(ok:bool,reason:String,info=""):
	if not ok:
		errors+=1
		if errors<20: printerr("FAIL ",reason," ",info)

func _initialize(): run.call_deferred()

func run():
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed=false
	game.menu.options.traffic=0
	game.menu.start_place(Geo.places()[18])
	for i in 14: await physics_frame
	graph.build(game,Vector2.ZERO)
	var seen:={}
	for edge in graph.incoming.get("7579296340",[]):
		var a:=APPROACH.find(edge.way)
		if a<0: continue
		check(edge.count==4 and edge.signal and edge.group==(a<2),"approach",[a,edge.count])
		for lane in edge.count:
			var plan:Dictionary=graph.plan(edge,lane)
			var expected:Array=LEGAL[a][lane]
			check(not plan.link.is_empty(),"dead-ended turn",[a,lane])
			if not plan.link: continue
			check(plan.link.edge.way==APPROACH[expected[0]] and plan.link.lane==expected[1],"turn assignment",[a,lane])
			var at:Vector2=plan.line.sample_baked(plan.bar)
			check(-at.dot(edge.last)>22.5,"front beyond stop line",[a,lane,at])
			seen[Vector2i(a,lane)]=true
			wheels(plan,a,lane)
	check(seen.size()==16,"missing movement",seen.size())
	check(missed==0,"off pavement wheel probes",missed)
	print("Brooks mapped ",seen.size()," movements. ",probes," pavement probes, ",missed," gaps.")
	restrictions()
	print("Lane checks failures ",errors)
	quit(int(errors>0))

func wheels(plan:Dictionary,a:int,lane:int):
	var space:PhysicsDirectSpaceState3D=game.district.get_world_3d().direct_space_state
	var line:Curve2D=plan.line
	for i in ceili(plan.length-plan.join):
		var s:float=plan.join+i
		var f:=line.sample_baked(s-.3).direction_to(line.sample_baked(s+.3))
		for side in [-.77,.77]:
			var p:Vector2=line.sample_baked(s)+f.orthogonal()*side
			var q:Vector3=game.district.to_global(Vector3(p.x,game.district.elevation(p.x,p.y),p.y))
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*2.,q-Vector3.UP*2.))
			probes+=1
			if not hit or hit.collider.get_meta("surface","")!="asphalt":
				missed+=1
				if missed<4: print("Wheel ",a," ",lane," ",p," ",hit.collider.get_meta("surface","unknown") if hit else "none"," ",hit.collider.name if hit else "")

func restrictions():
	var g=Graph.new()
	g.rng.seed=313
	var way={"tags":{"highway":"secondary","oneway":"yes","maxspeed":"40 mph","maxspeed:forward":"25 mph"},
		"name":"one way","width":3.5,"id":"in"}
	var line:=PackedVector2Array([Vector2(-55,0),Vector2(0,0)])
	g.add_edge(way,"a","b",line,true)
	g.add_edge(way,"b","a",line,false)
	check(g.edges.size()==1,"one-way reversal")
	check(absf(g.edges[0].limit-11.176)<.01,"directional mph")
	for b in [["left",Vector2(0,-60)],["forward",Vector2(65,0)],["right",Vector2(0,55)]]:
		way.id=b[0]
		g.add_edge(way,"b",b[0],PackedVector2Array([Vector2.ZERO,b[1]]),true)
	g.collect_pack({"restrictions":[{"via":"b","from":"in","to":"left","restriction":"no_left_turn"}]})
	for i in 100:
		var result:Dictionary=g.choose(g.edges[0],0)
		check(result and result.edge.way!="left","forbidden turn")
	g.collect_pack({"restrictions":[{"via":"b","from":"in","to":"right","restriction":"only_right_turn"}]})
	for i in 100:
		var result:Dictionary=g.choose(g.edges[0],0)
		check(result and result.edge.way=="right","mandatory turn")
