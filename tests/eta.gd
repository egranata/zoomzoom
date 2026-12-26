extends SceneTree
const Estimate = preload("res://traffic/eta.gd")
const Router = preload("res://places/router.gd")
var failures := 0

func check(ok:bool,message:String):
	if not ok:
		printerr(message)
		failures += 1

func _initialize():
	var first := Vector2.ZERO
	var end := Vector2(200,0)
	var road := {"points":[[0,0],[100,0],[200,0]],"tags":{"highway":"primary","maxspeed:forward":"36","maxspeed:backward":"40 mph"}}
	var forward := Router.new().solve(first,end,[[road]])
	var back := Router.new().solve(end,first,[[road]])
	check(is_equal_approx(Estimate.estimate(forward,0,first,null),20.),"36 km/h conversion")
	check(is_equal_approx(Estimate.estimate(back,0,end,null),200./(40.*.44704)),"reverse mph conversion")
	var traffic := {"density":1.,"cars":[]}
	var empty := Estimate.estimate(forward,0,first,traffic)
	check(empty>20.,"missing density")
	var stopped := {"forward":Vector2.RIGHT,"at":Vector3(100,2,1.7),"speed":0.}
	traffic.cars = [stopped]
	var queued := Estimate.estimate(forward,0,first,traffic)
	check(is_equal_approx(queued,empty+3.),"queue across segment boundary")
	check(is_equal_approx(Estimate.estimate(forward,1,Vector2(150,0),traffic),empty/4.),"counted a car behind the driver")
	stopped.forward = Vector2.LEFT
	check(is_equal_approx(Estimate.estimate(forward,0,first,traffic),empty),"opposing traffic")
	stopped.forward = Vector2.RIGHT
	stopped.at.z = 20.
	check(is_equal_approx(Estimate.estimate(forward,0,first,traffic),empty),"side road")
	forward.erase("speeds")
	check(is_equal_approx(Estimate.estimate(forward,0,first,null),20.),"legacy trip")
	print("ETA errors ",failures)
	quit(int(failures!=0))
