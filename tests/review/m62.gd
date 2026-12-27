extends SceneTree

const Geo = preload("res://places/geo.gd")
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize():
	run.call_deferred()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or FileAccess.file_exists(Geo.FILE) or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	Geo.save({"options":{"model":300,"abs_enabled":"yes","traction_control":false}})
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	var menu = game.menu
	menu.garage_button.pressed.emit()
	await process_frame
	var panel = menu.planner
	verify(panel.settings.model in [0,1,2] and panel.settings.abs_enabled,"malformed prefs")
	var views = panel.find_children("*","SubViewport",true,false)
	verify(views.size()==3,"preview count")
	for view in views:
		var camera = view.get_camera_3d()
		var bounds := Rect2(Vector2(360,140),Vector2.ZERO)
		for part in view.find_children("*","MeshInstance3D",true,false):
			for vertex in part.mesh.get_faces():
				bounds = bounds.expand(camera.unproject_position(part.global_transform * vertex))
		print("preview pixels ",bounds)
		verify(Rect2(0,0,720,280).encloses(bounds) and bounds.size.x>300,"cropped or missing mesh")
	panel.get_node("abs_enabled").button_pressed = false
	panel.get_node("Cancel").pressed.emit()
	panel.find_child("Select1",true,false).pressed.emit()
	verify(menu.home.visible and menu.options.abs_enabled and Geo.prefs().options.abs_enabled,"cancel leaked")
	menu.garage_button.pressed.emit()
	panel = menu.planner
	var before = menu.options.duplicate()
	if DirAccess.make_dir_absolute(Geo.FILE+".tmp")!=OK:
		quit(2)
		return
	panel.find_child("Select1",true,false).pressed.emit()
	verify(menu.planner==panel and panel.notice.text.contains("Could not save") and menu.options==before,"failed write leaked")
	DirAccess.remove_absolute(Geo.FILE+".tmp")
	panel.leave()
	for i in [2,0,1]:
		menu.garage_button.pressed.emit()
		panel = menu.planner
		panel.get_node("abs_enabled").button_pressed = i==0
		panel.get_node("traction_control").button_pressed = i==1
		panel.find_child("Select"+str(i),true,false).pressed.emit()
		menu.settings()
		menu.planner.launch()
		verify(Geo.prefs().options.model==i,"lost garage selection")
		menu.launch(-1)
		for tick in 10: await physics_frame
		verify(game.car.model==i and game.compact.model==i and game.compact.wheels.size()==4,"model mismatch")
		verify(game.car.abs_enabled==(i==0) and game.car.traction_control==(i==1),"assists")
		game.show_menu()
		await process_frame
		menu = game.menu
		verify(menu.options.model==i,"relaunch")
	print("garage review failures ",failed)
	quit(int(failed))
