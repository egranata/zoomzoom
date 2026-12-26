extends SceneTree

var map := preload("res://places/preview_map.gd").new()
var picks := PackedVector2Array()
var failures := 0

func check(ok:bool,reason:String):
	if ok: return
	failures += 1
	printerr("FAIL ",reason)

func mouse(pixel:Vector2,button:int=MOUSE_BUTTON_LEFT,down:bool=true):
	var event := InputEventMouseButton.new()
	event.position = map.get_global_transform_with_canvas()*pixel
	event.button_index = button
	event.pressed = down
	root.push_input(event,true)

func move(pixel:Vector2,down:bool):
	var motion := InputEventMouseMotion.new()
	motion.position = map.get_global_transform_with_canvas()*pixel
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(motion,true)

func click(pixel:Vector2):
	move(pixel,false)
	mouse(pixel)
	mouse(pixel,MOUSE_BUTTON_LEFT,false)

func _initialize(): run.call_deferred()

func run():
	map.position = Vector2(100,130)
	map.size = Vector2(548,391)
	map.scale = Vector2.ONE*.8
	map.process_mode = Node.PROCESS_MODE_ALWAYS
	map.picked.connect(func(p): picks.append(p))
	root.add_child(map)
	paused = true
	await process_frame
	var start := Vector2(81000,-90000)
	var target := Vector2(92500,-128000)
	var via := Vector2(0,7000)
	map.set_view(start,target,PackedVector2Array([start,via,target]),PackedVector2Array([start,target]))
	for p in [start,target,via]:
		check(Rect2(Vector2.ZERO,map.size).grow(-40).has_point(map.to_pixel(p)),"unfitted route")
	var initial := map.zoom
	var cursor := Vector2(195,110)
	var anchor := map.to_map(cursor)
	move(cursor,false)
	mouse(cursor,MOUSE_BUTTON_WHEEL_UP)
	mouse(cursor,MOUSE_BUTTON_WHEEL_UP,false)
	check(map.zoom>initial and anchor.distance_to(map.to_map(cursor))<.04,"zoom at pointer")
	var delta := Vector2(70,60)
	mouse(cursor)
	move(cursor+delta,true)
	mouse(cursor+delta,MOUSE_BUTTON_LEFT,false)
	check(anchor.distance_to(map.to_map(cursor+delta))<.04 and not picks,"pan")
	var current := map.center
	map.set_view(start,target,[],[],false)
	check(map.center==current,"lost camera on refresh")
	click(cursor+delta)
	check(picks.size()==1 and picks[0].distance_to(anchor)<.04,"location pick")
	for id in ["ZoomIn","ZoomOut","Fit"]:
		var b:Button = map.get_node(id)
		var before := map.zoom
		click(b.position+b.size*.5)
		check(before!=map.zoom and picks.size()==1,id)
	map.set_view(start,Vector2.INF,[],[])
	check(map.zoom==.6 and map.center==start,"local view")
	map.selectable = false
	click(cursor)
	check(picks.size()==1,"read-only view")
	map.selectable = true
	mouse(cursor)
	map.hide()
	map.show()
	mouse(cursor,MOUSE_BUTTON_LEFT,false)
	check(picks.size()==1,"hidden drag picked a location")
	map.set_view(start,start,[start,start],[])
	check(is_finite(map.zoom) and map.zoom>0,"coincident markers")
	map.set_view(start,target,[],[])
	map.size = Vector2(470,320)
	await process_frame
	check(Rect2(Vector2.ZERO,map.size).grow(-40).has_point(map.to_pixel(target)),"resize")
	if "--profile-map" in OS.get_cmdline_user_args(): await dense_streets()
	print("Map camera failures ",failures)
	quit(int(failures>0))

# Use --fixed-fps 60 --script "$PWD/tests/map_camera.gd" -- --profile-map
# to avoid frame throttling. Timings include process work between redraws.
func dense_streets():
	var roads := PackedVector2Array()
	seed(6740)
	for i in 20000:
		var a := Vector2(randf_range(-5000,5000),randf_range(-5000,5000))
		roads.append(a)
		roads.append(a+Vector2(randf_range(-50,50),randf_range(-50,50)))
	map.size = Vector2(548,391)
	map.set_view(Vector2.ZERO,Vector2.INF,[],roads)
	for scale_px in [.6,.04]:
		map.zoom = scale_px
		for j in 6: await process_frame
		var t := Time.get_ticks_usec()
		for j in 100:
			map.center.x += 3.
			map.queue_redraw()
			await process_frame
		print("20,000 street segments at ",scale_px," px/m, mean ",(Time.get_ticks_usec()-t)/100.," µs per frame")
