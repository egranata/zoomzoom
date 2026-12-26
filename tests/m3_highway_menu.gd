# Use a disposable cold cache.
# XDG_DATA_HOME=$(mktemp -d) .deps/godot --headless --fixed-fps 60 --path game --script "$PWD/tests/m3_highway_menu.gd" -- --menu --offline-cache
extends SceneTree

var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		printerr("FAIL ", label)
		failures += 1

func tap(key: Key):
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	for state in [true,false]:
		event.pressed = state
		root.push_input(event,true)

func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	var starts := ["South","HamiltonPin","NorthDot","PolsonPin"]
	for i in starts.size():
		for f in 5: await physics_frame
		var tab = game.menu.find_children("Highway","Button",true,false)[0]
		check(not tab.disabled,"US 93 available")
		tab.pressed.emit()
		var button = game.menu.find_children(starts[i],"Button",true,false)[0]
		check(root.get_visible_rect().encloses(button.get_global_rect()),"button in viewport")
		button.pressed.emit()
		for f in 12: await physics_frame
		check(paused and "retry" in game.banner.text,"missing spawn pauses")
		tap(KEY_UP)
		for f in 3: await physics_frame
		check(paused,"failed retry leaves simulation paused")
		game.district.stream.offline = false
		tap(KEY_UP)
		for f in 42: await physics_frame
		print(starts[i]," ",game.approach," ",game.car.position," ",game.car.surface," ",game.location.text)
		check(game.approach==12+i and game.car.surface=="asphalt" and not paused,"retry on pavement")
		if i==3:
			# Simulate a failed dependency without altering any real files.
			var stream = game.district.stream
			var p := Vector2(game.car.position.x,game.car.position.z)
			var k := Vector2i((p/250).floor())
			var prev = stream.required[k]
			stream.required[k] = "missing"
			for f in 3: await physics_frame
			check(paused and "retry" in game.banner.text,"missing road pauses mid-drive")
			tap(KEY_UP)
			for f in 3: await physics_frame
			check(paused,"unavailable road keeps drive paused")
			stream.required[k] = prev
			tap(KEY_UP)
			for f in 3: await physics_frame
			check(not paused,"restored road resumes")
		tap(KEY_ESCAPE)
		tap(KEY_ESCAPE)
		check(is_instance_valid(game.menu),"return to selector")
	print("US 93 menu failures ",failures)
	quit(int(failures>0))
