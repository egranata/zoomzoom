extends SceneTree

const Geo = preload("res://places/geo.gd")
# Each leg begins at a road or within the same forecourt. Turn manoeuvres
# between legs are not simulated. Map coordinates survive origin shifts.
const RUNS := [
	[0,"707080606",-4338.407,-75744.033,[[-46,21,-5,21],[0,21,0,-4]]],
	[0,"707080612",-4433.402,-76527.510,[[8,-13,8,10]]],
	[0,"881765685",-4353.389,-76090.304,[[0,56,0,-6]]],
	[0,"698413644",-8794.191,65977.363,[[0,14,0,-4]]],
	[0,"698413645",-8806.877,65962.900,[[4,29,4,5],[6,0,-6,0]]],
	[100,"1290671211",-278.573,-1632.934,[[28,3,-5,3]]],
	[100,"1087634409",458.282,-552.660,[[-18,25,2,-3]]]
]
var failures := 0

func _initialize(): run.call_deferred()

func run():
	for row in RUNS:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		var at := Vector2(row[2],row[3])
		game.menu.picker.online.button_pressed = false
		game.menu.start_place(Geo.unproject(Geo.region(row[0]).origin,at))
		if game.live or not game.running:
			printerr("Cannot launch ",row[1])
			failures += 1
		else:
			for leg in row[4]:
				await drive(game,row[1],at+Vector2(leg[0],leg[1]),at+Vector2(leg[2],leg[3]))
			if game.district.stream.attempts: failures += 1
		game.free()
		paused = false
		await process_frame
	print("Forecourt failures ",failures)
	quit(int(failures>0))

func drive(game,id:String,a:Vector2,b:Vector2):
	var dir := a.direction_to(b)
	var car = game.car
	game.pressed = ""
	game.district.focus(a,true)
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),Vector3(a.x,game.district.elevation(a.x,a.y)+.61,a.y)))
	for i in 60: await physics_frame
	var off := 0
	var moved := 0.
	var side := 0.
	for i in 700:
		game.pressed = "W" if car.speed_mps<10 else ""
		await physics_frame
		var delta := Vector2(car.map_position.x,car.map_position.z)-a
		moved = dir.dot(delta)
		side = maxf(side,absf(delta.cross(dir)))
		if car.surface!="asphalt":
			if not off: print("Off pavement ",id," at ",delta," surface ",car.surface)
			off += 1
		if paused or moved>=a.distance_to(b): break
	print(id," moved ",moved," expected ",a.distance_to(b)," lateral ",side," off ",off," paused ",paused)
	if moved<a.distance_to(b) or side>1.5 or off or paused: failures += 1
