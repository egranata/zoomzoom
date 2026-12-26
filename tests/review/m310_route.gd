extends SceneTree

const Router=preload("res://places/router.gd")
var failures:=0
var checks:=0

class Border:
	func installed(v:Vector2):
		return v.x<0

func check(ok:bool,message:String):
	checks+=1
	if ok: return
	failures+=1
	printerr("FAIL ",message)

func link(id:String,nodes:Array,points:Array,one=1) -> Dictionary:
	return {"name":id,"id":id,"nodes":nodes,"points":points,"oneway":one}

func _initialize():
	var city=JSON.parse_string(FileAccess.get_file_as_string("res://city.json"))
	var arms=city.roads.filter(func(r): return r.id in ["342749196","173000604"])
	var rules=city.restrictions.filter(func(r): return r.id=="4863849")
	check(arms.size()==2 and rules.size()==1,"Airway Boulevard fixture")
	var start:=Vector2(-2178.666,-9646.462)
	var end:=Vector2(-2191.559,-9645.584)
	var turn:=Router.new().solve(start,end,[arms])
	check(not turn.has("error"),"unsigned Airway pairing")
	var banned:=Router.new().solve(start,end,[arms],rules)
	check(banned.has("error"),"Airway Boulevard no_u_turn allowed length="+str(banned.get("length")))
	var circle=city.roads.filter(func(r): return r.id=="912239018")
	var entry:=Vector2(2537.95,-4611.468)
	var exit:=Vector2(2536.386,-4613.08)
	check(not Router.new().solve(entry,exit,[circle]).has("error"),"roundabout forward")
	check(Router.new().solve(exit,entry,[circle]).has("error"),"implicit one-way roundabout reversed")
	var a:=Vector2(20,0)
	var b:=Vector2(80,0)
	var way:=link("A",["0","1"],[[0,0],[100,0]])
	for direction in [1,"yes","1","true",-1,"-1"]:
		way.oneway=direction
		var f=direction not in [-1,"-1"]
		var ok:=Router.new().solve(a if f else b,b if f else a,[[way]])
		check(absf(ok.get("length",0)-60)<.001,"wrong partial edge "+str(direction))
		check(Router.new().solve(b if f else a,a if f else b,[[way]]).has("error"),"backwards "+str(direction))
	way.oneway=1
	var north:=link("N",["1","2"],[[100,0],[100,-80]])
	var east:=link("E",["1","3"],[[100,0],[180,0]])
	var diagonal:=link("D",["3","2"],[[180,0],[100,-80]])
	var target:=Vector2(100,-80)
	for rule in [{"restriction":"only_straight_on","from":"A","via":"1","to":"E"},{"restriction":"no_left_turn","from":"A","via":"1","to":"N"}]:
		var result:=Router.new().solve(a,target,[[north,diagonal],[east,way]],[rule])
		check(result.get("names")==["A","E","D"],"detour "+str(rule))
	var overpass:=link("X",["a","b"],[[50,-80],[50,80]],0)
	check(Router.new().solve(a,Vector2(50,60),[[overpass,way]]).has("error"),"intersection invented")
	for dist in [89.99,90.,90.01]:
		check(Router.new().solve(a+Vector2.DOWN*dist,b,[[way]]).has("error")== (dist>90),"car snap "+str(dist))
	for dist in [239.99,240.,240.01]:
		check(Router.new().solve(a,b+Vector2.DOWN*dist,[[way]]).has("error")== (dist>240),"destination snap "+str(dist))
	for tags in [{"access":"private"},{"motor_vehicle":"no"},{"highway":"footway"},{"tunnel":"yes"}]:
		way.tags=tags
		check(Router.new().solve(a,b,[[way]]).has("error"),"prohibited car road "+str(tags))
	var installed:=link("Old",["w","e"],[[-100,10],[0,10]])
	var raw:=link("New",[],[[0,11],[100,11]])
	var west:=Vector2(-60,10)
	var new_end:=Vector2(55,11)
	var crossing:=Router.new().solve(west,new_end,[[installed],[raw]],[],Border.new())
	check(crossing.get("names")==["Old","New"],"chart seam")
	check(Router.new().solve(new_end,west,[[installed],[raw]],[],Border.new()).has("error"),"reversed one-way seam")
	check(Router.new().solve(west,new_end,[[installed],[raw]]).has("error"),"unrelated charts joined")
	print("Route checks ",checks," failures ",failures)
	quit(int(failures>0))
