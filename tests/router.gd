extends SceneTree
const Router = preload("res://places/router.gd")
func _initialize():
	var ways := [{"id":"a","points":[[0,0],[100,0]],"nodes":["1","2"],"backward":0},{"id":"b","points":[[100,0],[100,100]],"nodes":["2","3"]}]
	var turn := [{"from":"a","via":"2","to":"b","restriction":"no_right_turn"}]
	var start := Vector2(25,0)
	var end := Vector2(100,50)
	var route = Router.new().solve(start,end,[ways])
	assert(route.length==125 and route.points.size()==3)
	assert(Router.new().solve(end,start,[ways]).has("error"))
	assert(Router.new().solve(start,end,[ways],turn).has("error"))
	assert(Router.new().solve(start,Vector2(50,0),[ways]).length==25)
	assert(Router.new().solve(start,start,[ways]).length==0)
	print("PASS directed router")
	quit()
