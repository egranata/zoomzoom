extends SceneTree

func _initialize():
	var args := OS.get_cmdline_user_args()
	var region := args[-2]
	var stream = preload("res://highway_stream.gd").new(region=="elko",region=="seattle")
	var store = preload("res://trip_store.gd").new(stream)
	var plan: Dictionary = store.plans()[int(args[-1])]
	var info: Dictionary = store.preview(plan)
	var result: Dictionary = store.apply(plan,64*1048576,info.missing)
	result.total = info.total
	result.count = info.count
	result.missing = info.missing
	result.title = plan.title
	print("PREPARED ",JSON.stringify(result))
	quit(int(not result.ok or result.bytes!=info.missing))
