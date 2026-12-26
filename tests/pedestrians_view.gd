extends SceneTree

# Run ordinary physics ticks until a real walk phase. Suppress drawing while
# seeking so software rendering need only present the final camera view.
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func run():
	var dir := OS.get_environment("XDG_DATA_HOME")
	if not FileAccess.file_exists(dir+"/pedestrian-test") or DisplayServer.get_name()=="headless":
		quit(2)
		return
	RenderingServer.set_render_loop_enabled(false)
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed = false
	game.menu.options.traffic = 2
	game.menu.options.pedestrians = true
	game.menu.start_place(Geo.places()[10])
	for i in 9: await physics_frame
	var people = game.pedestrians
	var w = people.walkers.front()
	var nearest := INF
	var clearance := INF
	var largest := 0.
	for tick in 3600:
		await physics_frame
		if w.phase!="crossing": continue
		for vehicle in game.traffic.cars:
			for other in people.walkers:
				if other.phase!="crossing": continue
				var p := Vector2(vehicle.at.x,vehicle.at.z)
				var ends:Vector2 = other.cross*other.half
				var lane_point := Geometry2D.get_closest_point_to_segment(p,other.center-ends,other.center+ends)
				clearance = minf(clearance,p.distance_to(lane_point))
			if vehicle.at.distance_to(w.at)>40.: continue
			nearest = minf(nearest,vehicle.at.distance_to(w.at))
			largest = maxf(largest,vehicle.at.distance_to(vehicle.position))
		if w.p.distance_to(w.center)<1.35: break
	print("Crossing ",w.way," elapsed ",game.district.roads.elapsed," closest car ",nearest," pose error ",largest," closest car center to any occupied stripe ",clearance)
	if w.phase!="crossing" or nearest<2.5 or largest>1. or clearance<3.2:
		quit(1)
		return
	paused = true
	game.set_process(false)
	game.set_physics_process(false)
	for child in game.get_children():
		if child is CanvasLayer: child.hide()
	var center:Vector3 = people.ground(w,w.center)
	var offset:Vector2 = w.cross.orthogonal()*9.-w.cross*1.8
	game.camera.position = center+Vector3(offset.x,1.76,offset.y)
	game.camera.look_at(center+Vector3.UP*.94)
	game.camera.fov = 48.
	RenderingServer.set_render_loop_enabled(true)
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var frame:Image = root.get_texture().get_image()
	quit(int(frame.save_png(dir+"/cross.png")!=OK))
