extends SceneTree

# XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --path game --script "$PWD/tests/map_saved.gd" -- --menu --offline-cache
const Saved = preload("res://places/saved_trips.gd")
const Stream = preload("res://highway_stream.gd")
var failures := 0

func _initialize(): run.call_deferred()

func check(ok:bool,reason:String):
	if not ok:
		failures += 1
		printerr("FAIL ",reason)

func run():
	var home := OS.get_environment("XDG_DATA_HOME")
	var store = Saved.new(Stream.new(),false)
	if not home or not store.stream.offline or FileAccess.file_exists(store.INDEX) or store._inventory():
		printerr("Requires empty temporary profile and --offline-cache")
		quit(2)
		return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.show_trips()
	var panel = game.menu.planner
	check(not panel.preview.visible and panel.drive.disabled,"empty selection")
	var payload := "test tile"
	var spec := {"size":payload.length(),"sha":payload.sha256_text()}
	var tile:String = store.ROOT+spec.sha+".bin"
	check(store.stream.write_verified(tile,payload.to_utf8_buffer(),spec),"tile fixture")
	var start := Vector2(90178,-45555)
	var goal := start+Vector2(140,-90)
	var points := PackedVector2Array([start,start+Vector2.UP*700,goal])
	var roads := PackedVector2Array([start,goal])
	var trip := {"format":1,"tiles":{Vector2i.ZERO:spec},"bands":{},"host":300,
		"start":Transform3D(Basis.IDENTITY,Vector3(start.x,0,start.y)),
		"origin":{"label":"City"},"destination":{"label":"Park"},
		"route":{"points":points,"length":1400.}}
	check(store._publish(trip).ok,"legacy fixture")
	trip.goal = goal+Vector2.RIGHT*20
	trip.streets = roads
	trip.destination.label = "Lake"
	check(store._publish(trip).ok,"current fixture")
	panel.refresh()
	# A missing tile must block driving, but selecting a trip reads no tiles.
	DirAccess.remove_absolute(tile)
	var old:int = panel.ids.find_custom(func(key): return store.route_preview(key).roads.is_empty())
	var other := 1-old
	panel.select(old)
	var map = panel.preview
	check(map.visible and not map.selectable and store.route_preview(panel.selected).points==points and map._goal==goal,"legacy polyline")
	map.zoom_at(Vector2.ZERO,5.)
	panel.select(other)
	check(map._start==start and map._goal==trip.goal and store.route_preview(panel.selected).roads==roads,"saved endpoints")
	for point in points:
		check(Rect2(Vector2.ZERO,map.size).has_point(map.to_pixel(point)),"selection resets fit")
	panel.start()
	check(not game.running and "damaged" in panel.note.text,"drive still verifies scenery")
	DirAccess.remove_absolute(store.ROOT+panel.selected+".bin")
	panel.select(old)
	panel.select(other)
	check(not map.visible and panel.drive.disabled and not panel.remove.disabled,"stale or unremovable damaged preview")
	panel.ask_remove()
	panel.ask_remove()
	check(panel.ids.size()==1 and not map.visible,"removal clears map")
	panel.select(0)
	check(map.visible and map._goal==goal and not store.stream.attempts,"remaining route")
	print("Saved preview failures ",failures)
	quit(int(failures>0))
