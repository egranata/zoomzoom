extends "drive_cache.gd"

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/long-review"):
		quit(1)
		return
	await launch_fixture()
	gen.set_process(false)
	var center:=HOME+Vector2i.RIGHT
	var offset:Vector2=gen.base(center)
	var scene:={"heights":[],"roads":[[[0.,.5],[1.,.5],8.,"primary","Bridge Street",{},0]],"buildings":[[[[.2,.2],[.24,.2],[.24,.24],[.2,.24]],8,23,null,-1]],"cover":[]}
	for i in 4225: scene.heights.append(0.)
	var builder=preload("res://live/mesh.gd").new()
	var t:=Thread.new()
	check(t.start(builder.build.bind(scene,gen.span,offset,gen.settings.memory))==OK,"worker did not start")
	# Intentionally block the main thread throughout the build.
	var tile:Dictionary=t.wait_to_finish()
	check(tile.get("arrays",{}).size()>=4 and not tile.meshes and not tile.shapes,"worker published renderer objects")
	tile.merge({"year":0,"version":"fixture","source_ms":1,"build_ms":2,"hits":1,"surface":builder})
	gen.mount(center,tile)
	check(not tile.has("arrays") and tile.roads[0].name=="Bridge Street","publication did not finish")
	for layer in ["ground","walls","asphalt"]:
		var faces:PackedVector3Array=tile.meshes[layer].get_faces()
		check(faces.size()==tile.counts[layer]*3 and faces==tile.shapes[layer].get_faces(),"mesh and collision disagree "+layer)
	for i in 4: await physics_frame
	var space=game.car.get_world_3d().direct_space_state
	for probe in [[.50,"asphalt",.105],[.22,"walls",8.],[.35,"ground",0.]]:
		var pos:Vector2=offset+Vector2(.22,probe[0])*gen.span
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(pos.x,20,pos.y),Vector3(pos.x,-5,pos.y))
		var hit:Dictionary=space.intersect_ray(ray)
		print("Probe ",probe[1]," hit ",hit.get("position"))
		check(hit and hit.collider.get_parent().name==probe[1] and absf(hit.position.y-probe[2])<.005,"incorrect ray "+probe[1])
	fixture(2)
	gen.set_process(true)
	gen.focus(Vector2(2.5,.5)*gen.span,true)
	gen._process(.016)
	OS.delay_msec(8)
	check(gen.thread and gen.thread.is_alive() and gen.target==HOME+Vector2i(2,0),"expected live worker at shutdown")
	var mode:=OS.get_cmdline_user_args()[-1]
	print("Busy exit ",mode," failures ",errors)
	if mode=="remove":
		game.free()
		await process_frame
		check(not is_instance_valid(gen),"streamer survived removal")
		print("Removed drive failures ",errors)
	quit(int(errors>0))
