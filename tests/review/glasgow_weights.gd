extends SceneTree

const Router=preload("res://places/router.gd")
var errors:=0
var checks:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",why)

func edge(kind:String,nodes:Array,points:Array)->Dictionary:
	return {"name":kind,"nodes":nodes,"points":points,"tags":{"highway":kind},"oneway":1}

func _initialize():
	var a:=Vector2(-15,0)
	var b:=Vector2(121,0)
	var approach:=edge("primary",["in","A"],[[-20,0],[0,0]])
	var exit:=edge("primary",["B","out"],[[100,0],[130,0]])
	for kind in ["track","service"]:
		var limit:=2. if kind=="track" else 1.5
		var shortcut:=edge(kind,["A","B"],[[0,0],[100,0]])
		for delta in [-1.,1.]:
			var length:float=limit*100.+delta
			var h:float=(length-100.)/2.
			var detour:=edge("secondary",["A","P","Q","B"],[[0,0],[0,h],[100,h],[100,0]])
			for order in [[shortcut,detour],[detour,shortcut]]:
				var groups:=[[approach,exit],order]
				var result:=Router.new().solve(a,b,groups)
				var want:=length if delta<0. else 100.
				check(absf(result.get("length",INF)-want-36.)<.01,"weighted distance "+kind+" "+str(length))
				check((kind in result.get("names",[]))==(delta>0.),"preference "+kind)
				check("error" in Router.new().solve(b,a,groups),"wrong-way "+kind)
			var restricted:=shortcut.duplicate(true)
			restricted.tags.access="private"
			var legal:=Router.new().solve(a,b,[[approach,restricted,detour,exit]])
			check(absf(legal.get("length",INF)-length-36.)<.01,"private access")
		var only:=Router.new().solve(Vector2(10,0),Vector2(90,0),[[shortcut]])
		check(absf(only.get("length",INF)-80.)<.01,"snapped "+kind)
		var broken:=shortcut.duplicate(true)
		broken.nodes[1]="unrelated"
		check("error" in Router.new().solve(a,b,[[approach,broken,exit]]),"false join "+kind)
	print(checks," weighting checks, ",errors," failures")
	quit(int(errors>0))
