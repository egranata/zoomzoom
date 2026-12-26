# Accelerated visual audit with the same driver and 60 Hz vehicle physics.
extends "roundtrip.gd"

var frames := PackedInt64Array()
var previous_draw := 0
var video_peak := 0
var output: String
var captures := [2,254,256,680,850,1150,1318,1320,1538,1579,1582,1595,1602,1640,1660,1750,1978,1980,2800,3042,3044,3300]

func _initialize():
	output = OS.get_cmdline_user_args()[-1].get_base_dir()
	RenderingServer.frame_post_draw.connect(measure)
	# Resume only ordinary desktop pauses between rendered frames. A blocked
	# stream still stops the drive, as do all pauses in the headless tests.
	physics_frame.connect(resume_capture)
	super()

func resume_capture():
	if not paused or not root.get_child_count(): return
	var game = root.get_child(0)
	if game.running and not game.blocked_at.is_finite() and game.pressed=="P":
		print("Desktop pause at ",Engine.get_physics_frames())
		paused = false
		game.pressed = ""

func measure():
	var now := Time.get_ticks_usec()
	if previous_draw: frames.append(now-previous_draw)
	previous_draw = now
	video_peak = maxi(video_peak,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
	var seconds := Engine.get_physics_frames()/60.
	if captures and seconds>=captures[0]:
		var stamp: int = captures.pop_front()
		var result := root.get_texture().get_image().save_png(output.path_join("i80-%04d.png"%stamp))
		if result!=OK: fail("capture failed")
		print("Frame ",stamp," s, GPU bytes ",video_peak)
		previous_draw = 0

func _finalize():
	if frames: print("Draw intervals (us) ",percentiles(frames)," frames ",frames.size()," peak GPU bytes ",video_peak)
