extends SceneTree
func _initialize():
	var c = preload("res://conditions.gd").new()
	c.set_hour(23.5)
	c.rate = 600
	c.advance(6)
	assert(is_equal_approx(c.hour,.5) and c.daylight==0)
	c.set_hour(12)
	assert(c.daylight==1 and c.valid(c.snapshot()))
	print("Clock OK")
	quit()
