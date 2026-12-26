extends Node3D

var body: RigidBody3D
var ticks := 0
var start_usec: int
var start_frame: int
var finite := false
var capture_path := ""
var fell := false

func fail(message: String) -> void:
	push_error(message)
	set_physics_process(false)
	get_tree().quit(1)

func make_box(target: PhysicsBody3D, size: Vector3, center: Vector3, material: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	visual.mesh = mesh
	target.add_child(visual)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	target.add_child(collision)
	target.position = center
	add_child(target)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	finite = args.has("--smoke")
	var capture := args.find("--capture")
	if capture >= 0:
		if capture + 1 >= args.size() or DisplayServer.get_name() == "headless":
			fail("Capture requires a graphical display and a PNG filename")
			return
		capture_path = args[capture + 1]
		finite = true
	if not ClassDB.class_exists("DriveCore"):
		fail("DriveCore extension missing")
		return
	var core: RefCounted = ClassDB.instantiate("DriveCore")
	if not is_equal_approx(core.call("mph", 26.8224), 60.0):
		fail("DriveCore speed conversion failed")
		return
	if ProjectSettings.get_setting("physics/3d/physics_engine") != "Jolt Physics":
		fail("Expected Jolt Physics")
		return
	var image := Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.fill(Color("769085"))
	image.set_pixel(0, 0, Color("526960"))
	image.set_pixel(1, 1, Color("526960"))
	var checker := StandardMaterial3D.new()
	checker.albedo_texture = ImageTexture.create_from_image(image)
	checker.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	checker.uv1_scale = Vector3(6, 6, 1)
	make_box(StaticBody3D.new(), Vector3(12, 0.2, 12), Vector3(0, -0.1, 0), checker)
	var orange := StandardMaterial3D.new()
	orange.albedo_color = Color("ff8620")
	body = RigidBody3D.new()
	make_box(body, Vector3.ONE, Vector3(0, 4, 0), orange)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, 35, 0)
	light.shadow_enabled = true
	add_child(light)
	var camera := Camera3D.new()
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("96c8e6")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color.WHITE
	camera.environment.ambient_light_energy = 0.55
	add_child(camera)
	camera.look_at_from_position(Vector3(4, 3, 6), Vector3.UP)
	start_usec = Time.get_ticks_usec()
	start_frame = Engine.get_frames_drawn()

func _physics_process(_delta: float) -> void:
	ticks += 1
	if body.linear_velocity.y < -2.0:
		fell = true
	if ticks != 180:
		return
	set_physics_process(false)
	if not fell or absf(body.position.y - 0.5) > 0.02 or body.linear_velocity.length() > 0.01:
		fail("Dynamic collision failed")
		return
	var fps := float(Engine.get_frames_drawn() - start_frame) * 1e6 / (Time.get_ticks_usec() - start_usec)
	if not capture_path.is_empty():
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		if frame == null or frame.save_png(capture_path) != OK:
			fail("Could not write capture")
			return
	print("PASS M0 ticks=180 body_y=%.5f renderer=%s fps=%.2f Jolt Physics + DriveCore" % [body.position.y, RenderingServer.get_video_adapter_name(), fps])
	if finite:
		get_tree().quit()
