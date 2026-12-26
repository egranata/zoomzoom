extends SceneTree
const AT := Vector2(17858.7,-12950)

func _initialize():
	run.call_deferred()

func run():
	var district=load("res://missoula.gd").new(true)
	root.add_child(district)
	district.focus(AT,true)
	var stream=district.stream
	stream.close()
	print("COUNTERS ",JSON.stringify([district.available(AT),stream.attempts,stream.stats,
		stream.activation_usec.size(),district.tile_usec.size(),district.resident.size()-district.partial_usec.size()]))
	quit()
