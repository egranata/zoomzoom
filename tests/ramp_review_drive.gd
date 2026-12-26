extends SceneTree

# Island Crest Way off-ramp. Start on OSM 160643780, cross the mapped
# underground span 160643778 and continue onto 160634175.
const Geo = preload("res://places/geo.gd")
const A = Vector2(8232.727,4150.138)
const B = Vector2(8144.503,4076.068)
var START := A+Vector2(8342.982-8232.727,4247.802-4150.138).normalized()*24.
var END := B+B.direction_to(Vector2(8048.326,4005.0))*22.

func _initialize(): run.call_deferred()

func fail(reason:String):
	printerr("FAIL ",reason)
	quit(1)

func run():
	var game = preload("res://main.tscn").instantiate()
	root.add_child(game)
	game.menu.picker.online.button_pressed = false
	game.menu.start_place(Geo.unproject(Geo.region(200).origin,START))
	if not game.running or game.live or paused: return fail("no installed start")
	var d = game.district
	var ways := []
	for id in ["160643780","160643778","160634175"]:
		if not d.roads.by_id.has(id): return fail("missing "+id)
		ways.append(d.roads.by_id[id])
	var route = preload("res://places/router.gd").new().solve(START,END,[ways])
	var reverse = preload("res://places/router.gd").new().solve(END,START,[ways])
	print("Ramp route ",route.get("length",route.get("error"))," reverse ",reverse.get("error"))
	var origin:Vector3 = game.car.start_transform.origin
	if Vector2(origin.x,origin.z).distance_to(START)>.1: return fail("wrong start "+str(origin))
	var axis := A.direction_to(B)
	var worst := 0.
	var distance := 0.
	var air := 0
	var dirt := 0
	var peak := 0.
	for i in 1400:
		await physics_frame
		if paused: return fail("drive paused")
		if i<60: continue
		var at:Vector3 = game.car.map_position
		var p := Vector2(at.x,at.z)
		distance = (p-A).dot(axis)
		var direction := axis
		var offset := p-A
		if distance< -4.: direction = START.direction_to(A)
		elif distance>A.distance_to(B)-4.:
			direction = B.direction_to(END)
			offset = p-B
		var lateral := offset.cross(direction)
		worst = maxf(worst,absf(lateral))
		peak = maxf(peak,game.car.speed_mps)
		if game.car.surface=="air": air+=1
		if game.car.surface=="dirt": dirt+=1
		game.pressed = "W" if game.car.speed_mps<12 else ""
		var facing := -Vector2(game.car.basis.z.x,game.car.basis.z.z).normalized()
		var target := -clampf(facing.angle_to(direction)*.55+lateral*.046,-.13,.13)
		if target>game.car.steer+.004: game.pressed += "A"
		if target<game.car.steer-.004: game.pressed += "D"
		if distance>A.distance_to(B)+20.: break
	print("Ramp travel ",distance+24.," peak ",peak," max lateral ",worst," air ",air," dirt ",dirt," requests ",d.stream.attempts)
	if distance<A.distance_to(B)+20. or worst>1.4 or air or dirt or d.stream.attempts: return fail("drive")
	if absf(route.get("length",0.)-(46.+A.distance_to(B)))>.1 or not reverse.has("error"): return fail("one-way routing")
	quit()
