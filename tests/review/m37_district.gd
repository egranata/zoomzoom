extends SceneTree

const District=preload("res://live/district.gd")
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok:bool,msg:String):
	if not ok:
		printerr("FAIL ",msg)
		failures += 1

func fixture():
	var d = District.new({"lat":43.615,"lon":-116.2023,"online":false,"photo":false,
		"quality":0,"transfer":1000,"memory":268435456})
	root.add_child(d)
	d.driver = RigidBody3D.new()
	d.add_child(d.driver)
	return d

func slow():
	OS.delay_msec(150)
	return {"error":"late response"}

func late_tile(request, wait_for_cancel:bool):
	var end := Time.get_ticks_msec()+2000
	if wait_for_cancel:
		while not request.stopped() and Time.get_ticks_msec()<end:
			OS.delay_msec(1)
	request.used=315
	request.attempts=3
	return {"meshes":{},"cost":100,"roads":[],"source_ms":0,"build_ms":0,"hits":0,"version":"late","year":0}

func check_close():
	for mode in ["pending","finished","exit","processed"]:
		var d=fixture()
		d.close()
		d.attempts=2
		d.transferred=50
		d.settings.transfer=950
		d.target=d.home+Vector2i.RIGHT
		var request=preload("res://live/job.gd").new()
		d.job=request
		d.thread=Thread.new()
		check(d.thread.start(late_tile.bind(request,mode in ["pending","exit"]))==OK,"late job start")
		if mode in ["finished","processed"]:
			var end:=Time.get_ticks_msec()+2000
			while d.thread.is_alive() and Time.get_ticks_msec()<end:
				OS.delay_msec(1)
			check(not d.thread.is_alive(),"late worker stalled")
		if mode=="processed":
			d._process(0.)
			check(d.tiles.has(d.target),"finished result missing")
		if mode=="exit":
			root.remove_child(d)
		else:
			d.close()
		check(d.thread==null and d.job==null,"job retained after "+mode)
		if mode!="processed":
			check(request.stopped() and d.tiles.is_empty() and d.cost==0 and d.stats.is_empty(),"stale tile mounted after "+mode)
		d.close()
		if d.is_inside_tree(): root.remove_child(d)
		check(d.attempts==5 and d.transferred==365 and d.settings.transfer==635,"wrong accounting after "+mode)
		print("Close ",mode," requests ",d.attempts," bytes ",d.transferred," left ",d.settings.transfer)
		d.free()

func run():
	check_close()
	var d=fixture()
	var tile={"meshes":{},"cost":100,"roads":[],"source_ms":0,"build_ms":0,"hits":1,"version":"test","year":0}
	d.mount(d.home,tile)
	d._process(0.)
	check(not d.ready_to_drive and not d.failure.is_empty(),"no-road area allowed driving")
	check(not d.thread,"no-road area scheduled a duplicate tile")
	d.free()
	d=fixture()
	check(d.home==Vector2i(2903,5981),"Boise start projection")
	var w:float=d.span
	d.tiles[d.home]={"roads":[]}
	d.ready_to_drive=true
	var p:=Vector2(w-5,w-5)
	check(not d.available(p),"unprepared corner")
	d.tiles[d.home+Vector2i.RIGHT]={}
	d.tiles[d.home+Vector2i.DOWN]={}
	check(not d.available(p),"missing diagonal")
	d.tiles[d.home+Vector2i.ONE]={}
	check(d.available(p),"valid corner rejected")
	d.tiles.clear()
	var turn := {"points":[[w-200,w*.5-45],[w,w*.5-45]]}
	d.mount(d.home,{"meshes":{},"cost":100,"roads":[turn],"source_ms":0,"build_ms":0,"hits":1,"version":"test","year":0})
	p=Vector2(w-550,w*.5)
	var east:Vector2i=d.home+Vector2i.RIGHT
	check(east not in d.predicted(p,Vector2(3,0)),"slow lookahead")
	check(east in d.predicted(p,Vector2(40,0)),"high-speed lookahead")
	check(east in d.predicted(p,Vector2(0,-40)),"missed border turn")
	d.tiles[d.home].border.clear()
	check(east not in d.predicted(p,Vector2(0,-40)),"lateral control did not isolate border prediction")
	var prior:float=d.ahead
	d.latency+=2
	d.predicted(p,Vector2(40,0))
	check(d.ahead>prior,"source latency ignored")
	d.driver.position=Vector3(p.x,0,p.y)
	d.driver.linear_velocity=Vector3(0,0,-40)
	d.target=east
	d.job=preload("res://live/job.gd").new()
	d.job.used=300
	d.thread=Thread.new()
	check(d.thread.start(slow)==OK,"could not start detour fixture")
	d._process(0.)
	check(d.job.stopped() and d.cancels==1,"obsolete work survived detour")
	OS.delay_msec(210)
	d.driver.linear_velocity=Vector3.ZERO
	d._process(0.)
	check(d.settings.transfer==700 and d.transferred==300,"cancelled bytes lost")
	check(east not in d.failed and east not in d.tiles,"detour published obsolete result")
	d.free()
	d=fixture()
	d.ready_to_drive=true
	d.driver.position=Vector3(d.span-25,0,d.span*.5)
	d.settings.memory=200
	for key in [d.home+Vector2i.LEFT,d.home,d.home+Vector2i.RIGHT]:
		d.mount(key,{"meshes":{},"cost":100,"roads":[],"source_ms":0,"build_ms":0,"hits":1,"version":"test","year":0})
	check(d.cost==200 and not d.tiles.has(d.home+Vector2i.LEFT),"failed to retire distant tile")
	check(d.tiles.has(d.home) and d.tiles.has(d.home+Vector2i.RIGHT),"unsafe memory retirement")
	# Slow the rendered loop for two measurement windows. Keep physics and
	# the network out of this check, then exercise the automatic range policy.
	d.set_process(false)
	d.driver.freeze=true
	for i in 44:
		OS.delay_msec(50)
		await process_frame
	d.driver.position=Vector3(d.span*.5,0,d.span*.5)
	d.next_update=0
	d.next_quality=-1
	d.auto_range=500.
	d._process(0.)
	print("Slow FPS ",Engine.get_frames_per_second()," visibility ",d.auto_range)
	check(d.auto_range==400.,"automatic range did not retreat")
	d.free()
	print("District failures ",failures)
	quit(int(failures>0))
