extends SceneTree
const Geo = preload("res://places/geo.gd")
const Stream = preload("res://highway_stream.gd")
const Store = preload("res://trip_store.gd")
var errors := 0
var args := OS.get_cmdline_user_args()

func _initialize(): run.call_deferred()

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/review46"):
		quit(2)
		return
	if "--pin" in args:
		var stream = Stream.new(false,true)
		var store = Store.new(stream)
		var result = store.apply(store.plans()[-1],128*1048576,128*1048576)
		print(result)
		stream.close()
		quit(int(not result.ok))
		return
	if "--expect-incompatible" in args:
		var stream = Stream.new(false,true)
		var store = Store.new(stream)
		var entry:Dictionary=store.state().get("current",{}).get("seattle",{})
		var rejected:bool=entry.has("bands") and not store.compatible(entry) and stream.allowed.is_empty()
		print("Prior base revision safely rejected ",rejected)
		stream.close()
		quit(int(not rejected or "--prepared-only" not in args))
		return
	var legacy := "--before-cuts" in args
	# Include both the original pre-SR520 snapshot and an intermediate
	# snapshot that already carries Montlake but lacks the new bores.
	var old_lake:=legacy and "--after-lake" not in args
	for pair in [[Vector2(2313.255,-2342.481),Vector2(2357.085,-2352.821),old_lake],
			[Vector2(2464.507,3664.78),Vector2(2516.793,3664.647),legacy],
			[Vector2(24.625,3302.757),Vector2(28.173,3281.633),legacy],
			[Vector2(3634.698,3622.942),Vector2(3564.191,3621.986),true],
			# Keep the I-5 mainline closed while the Union Street exit
			# beside it stays open on approach and inside the new bore.
			[Vector2(416.796,1084.168),Vector2(406.092,1124.193),true],
			[Vector2(403.559,1106.971),Vector2(376.935,1206.802),legacy,Vector2(402.52,1110.85)],
			[Vector2(416.796,1084.168),Vector2(403.559,1106.971),legacy,Vector2(405.249,1104.059)]]:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		var axis:Vector2 = pair[0].direction_to(pair[1])
		var at:Vector2 = pair[3] if pair.size()>3 else pair[1]-axis*12.
		game.menu.picker.online.button_pressed=false
		game.menu.start_place(Geo.unproject(Geo.region(200).origin,at))
		if not game.running or game.live:
			printerr("unavailable ",at)
			quit(1)
			return
		var d=game.district
		var expected:bool = pair[2]
		for direction in [-1.,1.]:
			game.car.basis = Basis(Vector3.UP,atan2(-axis.x*direction,-axis.y*direction))
			game.car.speed_mps=8.
			game.check_terrain(at,false)
			print("legacy ",legacy," at ",at," travel ",direction," stop ",game.tunnel_end)
			var stop:bool = direction>0 and expected
			if game.tunnel_end!=stop or paused!=stop or d.stream.attempts!=0 or not d.available(at): errors+=1
		game.free()
		paused=false
		await process_frame
	print("Portal failures ",errors)
	quit(int(errors>0))
