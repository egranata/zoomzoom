extends SceneTree
const Router=preload("res://places/router.gd")
var checks:=0
var errors:=0

func arm(label:String,a:Vector2,b:Vector2,tags:Dictionary,nodes:Array=[])->Dictionary:
	return {"name":label,"points":[[a.x,a.y],[b.x,b.y]],"tags":tags,"nodes":nodes,"oneway":1}

func expect(source:Vector2,sink:Vector2,ways:Array,ok:bool,reason:String):
	checks+=1
	var route:=Router.new().solve(source,sink,[ways])
	if route.has("error")==ok:
		printerr("FAIL ",reason," from ",source," to ",sink)
		errors+=1

func _initialize():
	for p in [Vector2(50,-49.9),Vector2(-100,99.9),Vector2(0,0),Vector2(-500,-500)]:
		var north:Vector2=p+Vector2.UP*100
		var west:Vector2=p+Vector2.LEFT*80
		var east:Vector2=p+Vector2.RIGHT*80
		var street:={"highway":"tertiary"}
		var main:=arm("Main",west,east,street)
		for gap in [0.,.01,.49,.649,.651,.80]:
			var tip:Vector2=p+Vector2.UP*gap
			var stem:=arm("Approach",north,tip,street)
			expect(north,east,[main,stem],gap<.65,"T gap "+str(gap))
			expect(north,east,[stem,main],gap<.65,"reverse input gap "+str(gap))
			expect(north,west,[stem,main],false,"wrong-way")
			expect(east,north,[stem,main],false,"against both one-ways")
		var branch:=arm("Branch",north,p,street)
		var crossing:=arm("Cross",north,p+Vector2.DOWN*70,street)
		expect(north,east,[main,crossing],false,"crossing through roads")
		expect(north,east,[main,branch,arm("Continuation",p,p+Vector2.DOWN*70,street)],false,"segmented overpass")
		var prepared:=arm("Identified",west,east,street,["a","b"])
		var spur:=arm("Mapped branch",north,p,street,["c","d"])
		expect(north,east,[prepared,branch],false,"prepared trunk")
		expect(north,east,[main,spur],false,"prepared spur")
		expect(north,east,[prepared,spur],false,"distinct ordered nodes")
		var identified:=arm("Prepared east",p,east,street,["d","e"])
		expect(north,east,[spur,identified],true,"shared prepared node")
		for tags in [{"highway":"trunk"},{"highway":"motorway"},{"highway":"primary","bridge":"yes"}]:
			expect(north,east,[arm("Main",west,east,tags),branch],false,"unsafe main "+str(tags))
			expect(north,east,[main,arm("Spur",north,p,tags)],false,"unsafe spur "+str(tags))
	print("Junction checks ",checks," failures ",errors)
	quit(int(errors>0))
