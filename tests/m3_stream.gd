extends SceneTree

# Exercise the same worker, verification and retirement code as the drive.
var stream := preload("res://highway_stream.gd").new("--elko" in OS.get_cmdline_user_args())
var peak := 0

func mount(_id: String, pack: Dictionary):
	assert(pack.has("tiles") and pack.has("roads") and pack.has("junctions"))

func unmount(_id: String, _pack: Dictionary):
	pass

func _initialize():
	var ids: Array = stream.manifest.bands.keys()
	if not stream.grid: ids.sort_custom(func(a,b): return int(a)<int(b))
	var start := Time.get_ticks_msec()
	var total := 0
	for id in ids:
		var p := Vector2(0,(float(id)+.5)*stream.manifest.span)
		if stream.grid: p = stream.boxes[id].get_center()
		stream.update(self,p,true)
		if not stream.active.has(id):
			printerr("Missing strip ",id)
			stream.close()
			quit(1)
			return
		total+=int(stream.manifest.bands[id].size)
		peak=maxi(peak,stream.active.size())
	stream.close()
	if stream.stats.write_failures:
		printerr("Failed to persist ",stream.stats.write_failures," scenery objects")
		quit(1)
		return
	print("Verified ",ids.size()," objects, ",total," bytes, peak ",peak,", elapsed ms ",Time.get_ticks_msec()-start," ",stream.stats)
	quit(int(ids.is_empty() or peak>(12 if stream.grid else 5) or stream.stats.failed>0))
