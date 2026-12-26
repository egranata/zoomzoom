extends SceneTree

# Drive across the Roanoke/Harvard deck transition, the Bellevue service
# loop that used to disappear beneath a lot, and the I-405 DEM seam.
const Geo = preload("res://places/geo.gd")
const LEGS := [
	["428222728", Vector2(1013,-2243.9),Vector2(1080,-2243.5)],
	["374784957", Vector2(12242,4976.2),Vector2(12290,4976.6)],
	["178601460", Vector2(12158,5073),Vector2(12165,5010)]]
var failures := 0

func _initialize(): run.call_deferred()

func run():
	for leg in LEGS:
		var game = preload("res://main.tscn").instantiate()
		root.add_child(game)
		await process_frame
		game.menu.picker.online.button_pressed = false
		game.menu.start_place(Geo.unproject(Geo.region(200).origin,leg[1]))
		if game.live or not game.running:
			printerr("Missing installed start ",leg[0])
			failures += 1
		else:
			await drive(game,leg[0],leg[1],leg[2])
		game.free()
		paused = false
		await process_frame
	print("Clearance drive failures ",failures)
	quit(int(failures>0))

func drive(game,id:String,a:Vector2,b:Vector2):
	var axis := a.direction_to(b)
	var car = game.car
	var roads = game.district.roads
	var start := Vector3(a.x,roads.deck_height(a,id)+.61,a.y)
	car.recover_at(Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),start))
	for i in 60: await physics_frame
	var off := 0
	var moved := 0.
	var side := 0.
	for i in 900:
		var delta := Vector2(car.map_position.x,car.map_position.z)-a
		moved = axis.dot(delta)
		var lateral := delta.cross(axis)
		side = maxf(side,absf(lateral))
		if car.surface!="asphalt": off += 1
		if paused or moved>=a.distance_to(b): break
		game.pressed = "W" if car.speed_mps<12 else ""
		var facing := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
		var steer := -clampf(facing.angle_to(axis)*.4+lateral*.03,-.07,.07)
		if steer>car.steer+.004: game.pressed += "A"
		if steer<car.steer-.004: game.pressed += "D"
		await physics_frame
	print(id," moved ",moved," expected ",a.distance_to(b)," lateral ",side," off ",off," paused ",paused)
	if moved<a.distance_to(b) or side>1.5 or off or paused or game.district.stream.attempts:
		failures += 1
