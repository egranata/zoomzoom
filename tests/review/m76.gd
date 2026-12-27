extends SceneTree
var failed := false

func verify(ok:bool,reason:String):
	if not ok:
		failed = true
		push_error(reason)

func _initialize(): run.call_deferred()

func run():
	if "--menu" not in OS.get_cmdline_user_args() or OS.get_environment("XDG_DATA_HOME").is_empty():
		quit(2)
		return
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.options.merge({"hour":12,"rate":0,"weather":0},true)
	game.menu.launch(-1)
	for i in 12: await physics_frame
	var camera = game.camera
	var car = game.car
	car.freeze = true
	car.basis = Basis.IDENTITY
	game.heading = Vector3.FORWARD
	game.view(1.)
	var low = game.camera_height
	car.position.y += .6
	game.view(1./60.)
	verify(game.camera_height>low and game.camera_height<low+.3,"vertical smoothing")
	car.position.y += 2.
	game.view(.001)
	verify(absf(game.camera_height-car.position.y)<.01,"vertical snap")
	var slow = camera.position.z-car.position.z
	for speed in [1.,-27.,45.]:
		game.heading = Vector3.FORWARD
		car.linear_velocity = Vector3(12.,3.,-speed)
		car.speed_mps = speed
		game.view(1.)
		print("speed ",speed," heading ",game.heading)
		verify(absf(game.heading.y)<.001 and game.heading.z<-.9,"stable horizontal heading")
		if speed<4: verify(absf(game.heading.x)<.001,"slow/reverse blend")
		else: verify(game.heading.x>.02 and game.heading.x<.25 and camera.position.z-car.position.z>slow,"forward slip blend and distance")
	var wall := StaticBody3D.new()
	wall.position = car.position+Vector3(0,2,3)
	var box := BoxShape3D.new()
	box.size = Vector3(4,5,.4)
	var shape := CollisionShape3D.new()
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	for i in 3: await physics_frame
	game.view(1.)
	verify(camera.position.z-car.position.z<3.,"wall avoidance")
	game.overhead = true
	game.view(1.)
	verify(camera.position.y-car.position.y>20 and camera.basis.is_finite(),"overhead")
	var sun = game.conditions.sun
	verify(sun.shadow_enabled and sun.directional_shadow_blend_splits and sun.directional_shadow_max_distance>110,"shadow configuration")
	var opacity = sun.shadow_opacity
	game.conditions.weather.set_target(2)
	game.conditions.advance(20.)
	verify(sun.shadow_opacity<opacity and sun.shadow_opacity>0,"cloud softening")
	var mixer = game.motor_audio
	var voices = mixer.voices
	verify(voices.land.stream.data!=voices.city.stream.data,"different ambient samples")
	var pitches := {}
	car.speed_mps = 0.
	for region in ["valley","desert","coast","open"]:
		mixer.region = region
		mixer._physics_process(.016)
		pitches[voices.land.pitch_scale] = true
		verify(voices.land.volume_db> -65 and (voices.city.volume_db> -65)==(region=="coast"),"regional ambient")
	verify(pitches.size()==4,"pitch differences")
	mixer.traffic = {"cars":[{"at":car.map_position+Vector3.LEFT*3.,"speed":2.}]}
	mixer._physics_process(.016)
	verify(voices.city.volume_db> -65,"near traffic")
	car.speed_mps = -35.
	mixer._physics_process(.016)
	verify(voices.land.volume_db< -65 and voices.city.volume_db< -65,"high-speed duck")
	car.speed_mps = 0.
	mixer.levels.ambient = 0.
	mixer._physics_process(.016)
	verify(voices.land.volume_db< -65 and voices.city.volume_db< -65,"ambient slider")
	print("Camera and sound failures ",failed)
	quit(int(failed))
