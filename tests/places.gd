extends SceneTree
const Geo = preload("res://places/geo.gd")
func _initialize(): run.call_deferred()

func run():
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	var picker=game.menu.picker
	var cached := "--offline-cache" in OS.get_cmdline_user_args()
	picker.online.button_pressed = not cached
	picker.address.text = "400 W Main St, Boise, ID"
	picker.submit()
	if cached and picker.search: quit(1);return
	while picker.search: await process_frame
	if not picker.matches or not picker.results.visible: printerr(picker.notice.text);quit(1);return
	var result:Dictionary = picker.matches[0]
	print(result)
	if absf(result.lat-43.614)>.005 or absf(result.lon+116.199)>.005: quit(1);return
	picker.submit()
	if not game.live: quit(1);return
	var t := Time.get_ticks_msec()
	while paused and Time.get_ticks_msec()-t<60000: await process_frame
	for i in 80: await physics_frame
	print("Boise ",game.car.position," ",game.car.surface," requests ",game.district.attempts)
	if paused or game.car.surface!="asphalt" or (cached and game.district.attempts): quit(1);return
	print("PASS")
	quit()
