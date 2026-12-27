extends SceneTree
func _initialize():
	var a = preload("res://weather.gd").new()
	a.setup({"changing":true})
	for i in 99: a.advance(1.)
	var b = preload("res://weather.gd").new()
	b.restore(a.snapshot())
	for i in 300:
		a.advance(.5)
		b.advance(.5)
		assert(a.rain==b.rain and a.cloud==b.cloud and a.snapshot()==b.snapshot())
	print("Weather OK")
	quit()
