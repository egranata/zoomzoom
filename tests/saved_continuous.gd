extends "continuous.gd"

# Reuse the through-drive controller after a fresh offline launch.
func run():
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.home.get_node("SavedTrips").pressed.emit()
	var panel = game.menu.planner
	if panel.list.item_count!=1: return fail("Expected one saved drive")
	panel.list.item_selected.emit(0)
	panel.drive.pressed.emit()
	if not game.running: return fail(panel.note.text)
	var deadline := Time.get_ticks_msec()+15000
	while paused:
		await process_frame
		if Time.get_ticks_msec()>deadline: return fail(game.banner.text)
	gen = game.generator()
	gps = game.gps
	if gen.settings.online or not gps.route or gps.route.length<180000: return fail("Invalid saved drive")
	await crossing()
