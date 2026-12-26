extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var start := Time.get_ticks_usec()
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await RenderingServer.frame_post_draw
	print("first draw seconds ", (Time.get_ticks_usec()-start)/1000000.)
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.physical_keycode = KEY_W
	event.pressed = true
	Input.parse_input_event(event)
	var frames := []
	var prev := Time.get_ticks_usec()
	for i in 480:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		frames.append((now-prev)/1000.)
		prev = now
	frames.sort()
	print("p50/p95/p99/max ms ",[frames[239],frames[455],frames[475],frames[-1]]," car ",game.car.position," size ",root.size)
	quit()
