extends SceneTree
func _initialize():
	var t := preload("res://traffic/traffic.gd").new()
	t.adapt(1.,1.,1.)
	assert(t.grip<.7 and t.caution==1. and t.pace<.75)
	t.adapt(1.,0.,0.)
	assert(t.grip<.7 and t.pace>.75)
	t.adapt(0.,0.,0.)
	assert(t.grip==1. and t.pace==1.)
	t.free()
	print("Traffic conditions OK")
	quit()
