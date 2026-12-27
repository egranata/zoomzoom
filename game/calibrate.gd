extends SceneTree
var car := preload("res://car.gd").new()
var road := StaticBody3D.new()
var ticks := 0
var sixty := 0.0
var gas := 0.0
var distance := 0.0
var mph := 0.0
var top := 0.0
var mpg := 0.0
var stop_distance := 0.0
var failures := 0

func check(ok: bool, name: String) -> void:
	if not ok:
		failures += 1
		push_error("Calibration failure: " + name)


func _initialize() -> void:
	if OS.get_cmdline_user_args():
		car.configure(int(OS.get_cmdline_user_args()[0]))
	print(car.spec.title)
	var floor_shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(80, 1, 12000)
	floor_shape.shape = slab
	road.position.y = -0.5
	road.add_child(floor_shape)
	root.add_child(road)
	car.position = car.SPAWN
	root.add_child(car)

func _physics_process(_delta: float) -> bool:
	ticks += 1
	if ticks <= 60:
		return false
	mph = car.speed_mps * 3600.0 / 1609.344
	if ticks <= 3660:
		car.command(true,false,false,false,false)
		if sixty == 0 and mph >= 60:
			sixty = float(ticks - 60) / 60
		if ticks == 3660:
			top = mph
			check(absf(sixty - car.spec.seconds) <= car.spec.seconds*.10, "acceleration")
			check(absf(top - car.spec.mph) <= car.spec.mph*.05, "top speed")
			print("0-60 s=", sixty, " top mph=", mph," pos=",car.position)
			car.recover()
	elif ticks < 4450:
		car.command(mph < 60,false,false,false,false)
	elif ticks == 4450:
		car.toggle_cruise()
		check(car.cruise_active, "cruise engagement")
		distance = -car.position.z
		gas = car.fuel_used_l
	elif ticks < 5250:
		car.command(false,false,false,false,false)
	elif ticks == 5250:
		mpg = (-car.position.z - distance) / 1609.344 * 3.78541 / (car.fuel_used_l - gas)
		print("mpg=",mpg, " current mph=",mph)
		check(absf(mpg - car.spec.mpg) <= car.spec.mpg*.1 and absf(mph - 60) < 1, "fuel economy")
		distance = -car.position.z
	elif ticks < 5430:
		if absf(mph)<.3: car.command(false,false,false,false,false)
		else:
			car.command(false, true, false, false, false)
	elif ticks == 5430:
		stop_distance = -car.position.z - distance
		print("dry 60-0 m=", stop_distance)
		check(stop_distance > 30 and stop_distance < 65, "braking distance")
		check(absf(mph) < 0.3 and car.gear > 0, "brake hold")
		check(not car.cruise_active, "brake cancels cruise")
		car.command(false, true, false, false, false)
	elif ticks < 5570:
		car.command(false, true, false, false, false)
	elif ticks == 5570:
		check(car.gear == -1 and mph < -3, "held brake to reverse")
		car.toggle_cruise()
		check(not car.cruise_active, "reverse rejects cruise")
		car.recover()
	elif ticks < 5600:
		car.command(false,false,false,false,false)
	elif ticks == 5600:
		check(car.position.distance_to(car.SPAWN) < 0.05 and car.gear == 1, "recovery")
		check(car.wheel_data.size() == 4, "wheel contacts")
		car.toggle_cruise()
		check(not car.cruise_active, "stationary rejects cruise")
	elif ticks < 5850:
		car.command(true,false,false,false,false)
	elif ticks == 5850:
		car.toggle_cruise()
	elif ticks < 5910:
		car.command(true,false,false,false,false)
	elif ticks == 5910:
		check(car.cruise_active and car.speed_mps > car.cruise_speed + 1.5, "throttle override")
	elif ticks < 6210:
		car.command(false,false,false,false,false)
	elif ticks == 6210:
		check(absf(car.speed_mps - car.cruise_speed) < 0.15, "resume cruise")
		car.command(false,false,false,false,true)
		check(not car.cruise_active, "handbrake cancels cruise")
	elif ticks == 6211:
		car.command(false,false,false,false,false)
		car.toggle_cruise()
		car.recover()
		check(not car.cruise_active, "recovery cancels cruise")
		print("PASS calibration" if failures == 0 else "FAIL calibration")
		quit(int(failures > 0))
	return false
