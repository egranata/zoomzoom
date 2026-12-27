extends SceneTree
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func shot(title:String):
	var dir := OS.get_environment("M7_VIEWS")
	if dir.is_absolute_path():
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png(dir+"/"+title+".png")==OK)

func run():
	if OS.get_environment("XDG_DATA_HOME").is_empty() or not Geo.offline():
		quit(2)
		return
	var map = preload("res://street_map.gd")
	assert(map.posted({"maxspeed":"80"},true)==50)
	assert(map.posted({"maxspeed":"25 mph","maxspeed:backward":"35 mph"},false)==35)
	assert(map.posted({"maxspeed":"signals"},true)==0)
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var menu = game.menu
	menu.picker.fill(Geo.places()[0])
	menu.conditions_panel()
	var panel = menu.planner
	panel.find_child("large",true,false).button_pressed = true
	panel.find_child("reduced",true,false).button_pressed = true
	panel.find_child("response",true,false).item_selected.emit(2)
	panel.keys.W.pressed.emit()
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = KEY_I
	root.push_input(event)
	await process_frame
	assert(panel.options.bindings.W==KEY_I)
	await shot("settings")
	panel.find_child("Apply",true,false).pressed.emit()
	assert(Geo.prefs().options.bindings.W==KEY_I)
	await process_frame
	assert("Prepared" in menu.picker.departure.text)
	await shot("launcher")
	menu.start_place(Geo.places()[0])
	assert(game.car.response==1.3 and game.cluster.scale.x>1.)
	game._input(event)
	assert("W" in game.pressed)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	game._input(click)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(200,25)
	game._input(motion)
	assert(absf(game.orbit)>1.)
	click.pressed = false
	game._input(click)
	game.view(1.)
	assert(absf(game.orbit)<.01)
	for i in 15:
		paused = false
		game.update_hints()
		await process_frame
	await shot("drive")
	print("Controls OK")
	quit()
