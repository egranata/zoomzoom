# Inject post-impact body states into a live Jolt simulation. The fixture never
# calls recovery code or writes any of the car's checkpoint variables.
extends SceneTree

var game
var car
var failures := 0
var spawn: Transform3D

func _initialize():
	run.call_deferred()

func check(ok: bool, reason: String):
	if not ok:
		printerr("FAIL ",reason)
		failures += 1

func advance(count: int, keys := ""):
	for i in count:
		game.pressed = keys
		await physics_frame

func settled(label: String):
	print(label," pose ",car.position," up ",car.basis.y.y," speed ",car.linear_velocity.length(),
		" spin ",car.angular_velocity.length()," ",car.surface)
	check(car.basis.y.y>.96 and car.surface=="asphalt",label+" upright on pavement")
	check(car.linear_velocity.length()<1 and car.angular_velocity.length()<.25,label+" residual momentum")
	check(not car.cruise_active and car.gear==1,label+" cruise cancelled, forward gear")
	check(car.start_transform.is_equal_approx(spawn),label+" original manual reset target")
	if game.district:
		check(game.district.available(Vector2(car.position.x,car.position.z)),label+" loaded location")
		check(absf(car.position.y-spawn.origin.y)<1,label+" stayed above lake on correct deck")

func place(angle: float, height: float, spin: float):
	var pose: Transform3D = car.transform
	pose.basis = spawn.basis * Basis(Vector3.BACK,angle)
	pose.origin.y = spawn.origin.y+height
	car.transform = pose
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = spawn.basis.z*spin

func impact_test():
	# Only the right side hits this temporary incline. Gravity, suspension
	# and the actual vehicle collision body determine whether the car rolls.
	var bump := StaticBody3D.new()
	var volume := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2,.2,4)
	volume.shape = box
	bump.add_child(volume)
	root.add_child(bump)
	for angle in [15.,25.,35.,45.]:
		for x in [3.7,4.1]:
			await advance(65,"R")
			bump.rotation.x = deg_to_rad(angle)
			bump.position = Vector3(x,2*sin(bump.rotation.x)-.13,-24)
			await advance(40)
			car.linear_velocity = Vector3(0,0,-40)
			var low := 1.
			for i in 210:
				await physics_frame
				low = minf(low,car.basis.y.y)
			var tag := "impact %.0f deg x=%.1f" % [angle,x]
			if angle<45:
				check(low<.25,tag+" tipped")
				settled(tag)
				check(car.position.z< -4 and car.position.z> -21,tag+" recovered locally before impact")
			else:
				print(tag," low ",low," last ",car.position)
				check(low>.7 and car.position.z< -21,tag+" upright collision did not rewind")
	bump.queue_free()

func run():
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	car = game.car
	spawn = car.start_transform
	await advance(45)
	settled("start")
	await advance(240,"W")
	await advance(1,"F")
	await advance(15)
	var before: Vector3 = car.position
	check(before.distance_to(spawn.origin)>15 and car.cruise_active,"driving before crash")
	place(PI,1,0)
	await advance(120)
	settled("upside down")
	print("Recovery displacement ",before.distance_to(car.position))
	check(before.distance_to(car.position)<15 and car.position.distance_to(spawn.origin)>10,"nearby recovery")
	await advance(65,"R")
	await advance(30)
	check(car.position.distance_to(spawn.origin)<.75,"manual R still returns to start")
	for sign_value in [1,-1]:
		place(sign_value*PI*.5,.34,0)
		await advance(120)
		settled("side "+str(sign_value))
	# An airborne but level vehicle should still obey gravity.
	place(0,3,0)
	await advance(15)
	check(car.position.y>spawn.origin.y+2 and car.linear_velocity.y<-.5,"upright jump preserved")
	await advance(130)
	settled("landed")
	# Rotate through the tipping point under momentum, then pause while tipped.
	place(0,4,9)
	var tipped := false
	for i in 32:
		await physics_frame
		if car.basis.y.y<.25:
			tipped = true
			break
	check(tipped,"angular impulse passed tipping threshold")
	paused = true
	var frozen: Transform3D = car.transform
	await advance(60)
	check(car.transform.is_equal_approx(frozen),"no recovery motion while paused")
	paused = false
	await advance(150)
	settled("after pause and spin")
	await advance(90,"W")
	check(car.speed_mps>2 and car.basis.y.y>.96 and car.surface=="asphalt","can drive after recovery")
	if not game.district: await impact_test()
	print("Rollover failures ",failures)
	quit(int(failures>0))
