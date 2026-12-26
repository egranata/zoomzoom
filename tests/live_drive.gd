extends SceneTree
var game
var start_ms := Time.get_ticks_msec()
var worst := 0
var last := 0
var frames := 0
var holds := 0
var args := OS.get_cmdline_user_args()
var city := "boise"

func _initialize(): run.call_deferred()

func fail(reason:String):
	printerr("FAIL ",reason)
	quit(1)

func run():
	game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	# Let the desktop settle focus on the menu before a fast cached launch.
	if DisplayServer.get_name()!="headless":
		while Time.get_ticks_msec()-start_ms<5500: await process_frame
	var panel = game.menu.picker
	city = args[-1]
	var sources := {"boise":[43.615,-116.2023],"missoula":[46.8701,-113.9896],"seattle":[47.6172,-122.3384],"elko":[40.8325,-115.7631]}
	panel.online.button_pressed = "--online" in args
	game.menu.options.photo = "--vectors" not in args
	panel.by_position.button_pressed = true
	panel.latitude.text = str(sources[city][0])
	panel.longitude.text = str(sources[city][1])
	if city=="boise":
		panel.submit()
	else:
		# The historical comparison intentionally exercises the raw generator
		# inside shipped coverage. Normal location starts prefer authored data.
		game.menu.world = game.menu.options.duplicate()
		game.menu.world.merge({"lat":sources[city][0],"lon":sources[city][1]})
		game.menu.world.online = panel.online.button_pressed
		game.menu.launch(300)
	var d = game.district
	if not d: return fail("Unable to start")
	while paused:
		await process_frame
		if d.failure or Time.get_ticks_msec()-start_ms>90000: return fail("Load "+d.failure)
	var start:Vector3 = game.car.position
	if "--gps" in args:
		var g = game.gps
		g.open()
		var at := Vector2(start.x,start.z)
		var goal := at+Vector2(1.,.70).normalized()*575.
		var place := preload("res://places/geo.gd").unproject(d.data.origin,goal)
		g.plan(place)
		if g.prepare.visible: g.load_missing()
		var limit := Time.get_ticks_msec()+50000
		while (g.worker or g.preparing) and Time.get_ticks_msec()<limit: await process_frame
		if not g.pending: return fail("GPS "+g.note.text)
		print("GPS ",g.note.text," start ",at," end ",goal)
		g.accept()
		if not g.destination or g.remaining>700: return fail("GPS detour")
	var peak := 0.
	var samples := []
	var max_step := 0.
	var last_p := start
	var air := 0
	var dirt := 0
	var crossed := false
	var steps := 0
	var next_tick := Time.get_ticks_usec()
	var paused_ms := 0
	var blocked_since := 0
	var waiting := false
	while steps<1800:
		await physics_frame
		if paused:
			if not game.blocked_at.is_finite(): return fail("Drive lost focus")
			if not waiting:
				holds += 1
				blocked_since = Time.get_ticks_msec()
			waiting = true
			if d.failure and not d.thread and not d.available(game.blocked_at): print("Unavailable ",d.failed," at ",game.blocked_at); return fail("Blocked "+d.failure)
			if d.available(game.blocked_at):
				if not game.retry_scenery(): return fail("Could not restart")
				paused = false
				waiting = false
				paused_ms += Time.get_ticks_msec()-blocked_since
				next_tick = Time.get_ticks_usec()
			if Time.get_ticks_msec()-start_ms>130000: return fail("Timeout")
			continue
		if "--paced" in args:
			next_tick += 16667
			OS.delay_usec(maxi(0,next_tick-Time.get_ticks_usec()))
		steps += 1
		var p:Vector3 = game.car.position
		if steps>40:
			max_step = maxf(max_step,p.distance_to(last_p))
			if game.car.surface=="air": air+=1
			if game.car.surface=="dirt": dirt+=1
		last_p = p
		if steps==48 and "--picture" in args:
			await RenderingServer.frame_post_draw
			var path := OS.get_environment("PICTURES")+"/"+city+("-base" if "--no-enhancements" in args else "-detail")+".png"
			if root.get_texture().get_image().save_png(path)!=OK: return fail("No screenshot")
		if steps==55 and "--short" in args: break
		if steps>60:
			game.pressed = "W" if game.car.speed_mps<32 else ""
			# Aim along the directed carriageway through the south tile boundary.
			var direction := Vector2(1.,.70).normalized()
			var offset := (Vector2(p.x,p.z)-Vector2(start.x,start.z)).cross(direction)
			var facing := -Vector2(game.car.basis.z.x,game.car.basis.z.z).normalized()
			var target := -clampf(facing.angle_to(direction)*.35+offset*.012,-.05,.05)
			if target>game.car.steer+.004: game.pressed += "A"
			if target<game.car.steer-.004: game.pressed += "D"
		peak = maxf(peak,game.car.speed_mps)
		if steps%60==0: samples.append([snappedf(p.x,.01),snappedf(p.z,.01)])
		if p.z>d.span+25:
			crossed = true
			break
	if "--gps" in args and (game.gps.destination or not "Arrived" in game.gps.guidance.text):
		return fail(game.gps.guidance.text)
	d.close()
	if "--online" not in args and (d.attempts or d.transferred): return fail("Offline request")
	print("DRIVE ",city," position ",start," distance ",start.distance_to(last_p)," peak ",peak," pause_ms ",paused_ms," holds ",holds," max_step ",max_step," air ",air," dirt ",dirt," calls ",d.attempts," bytes ",d.transferred," max frame ms ",worst," path ",samples)
	if "--short" not in args and (not crossed or peak<30 or max_step>1 or air or dirt):
		return fail("Boundary crossing")
	print("PASS ",city)
	quit()

func _process(_dt:float) -> bool:
	var now := Time.get_ticks_msec()
	if game and game.running and game.district.ready_to_drive and last:
		worst = maxi(worst,now-last)
	last = now
	frames += 1
	return false
