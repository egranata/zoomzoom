extends SceneTree
# Independent physical tests. Run with --fixed-fps 60 --headless --path game
# --script "$PWD/tests/review/m1_drive.gd". Execute from the repository root.
var car
var failures := 0
const ORIGIN := Vector3(2.5, 0.55, 0)

func _initialize():
    begin.call_deferred()

func check(value: bool, description: String):
    print("OK " if value else "FAILED ", description)
    if not value:
        failures += 1

func run(keys: String, count: int):
    for i in count:
        car.command("W" in keys, "S" in keys, "A" in keys, "D" in keys, "X" in keys)
        await physics_frame
        if not car.position.is_finite() or not car.linear_velocity.is_finite():
            push_error("Simulation diverged")
            quit(1)
            return

func spawn(pos: Vector3, yaw := 0.0):
    if car:
        car.queue_free()
        await physics_frame
    car = load("res://car.gd").new()
    root.add_child(car)
    car.position = pos
    car.rotation.y = yaw
    await run("", 90)
    print("Spawn ", car.position, " surface ", car.surface)

func road_y(x: float, z: float) -> float:
    var query = PhysicsRayQueryParameters3D.create(Vector3(x,20,z),Vector3(x,-5,z))
    var hit = root.world_3d.direct_space_state.intersect_ray(query)
    return hit.position.y if hit else NAN

func begin():
    var road = StaticBody3D.new()
    var contact = CollisionShape3D.new()
    var lane = BoxShape3D.new()
    lane.size = Vector3(14, 1, 7100)
    contact.shape = lane
    road.add_child(contact)
    root.add_child(road)
    road.position = Vector3(0, -0.5, -3500)
    await spawn(ORIGIN)
    var sixty := -1.0
    for i in 3600:
        await run("W", 1)
        if sixty < 0 and car.linear_velocity.length() > 26.8224:
            sixty = (i + 1)/60.0
    var top: float = car.linear_velocity.length() / 0.44704
    print("0–60 ", sixty, " s, top ", top, " mph")
    check(abs(sixty-8.5)<0.85 and abs(top-125)<6.25, "speed calibration")
    car.recover()
    await run("", 10)
    for i in 600:
        await run("W" if car.speed_mps<26.8224 else "", 1)
    var start_z: float = car.position.z
    var fuel: float = car.fuel_used_l
    for i in 2400:
        await run("W" if car.speed_mps<26.8224 else "", 1)
    var mpg: float = (start_z-car.position.z) / 1609.344 * 3.785411784 / (car.fuel_used_l-fuel)
    print("Cruise ", mpg, " mpg")
    check(abs(mpg-34)<3.4, "cruise fuel calibration")
    car.toggle_cruise()
    var target: float = car.cruise_speed
    await run("", 1800)
    check(car.cruise_active and abs(car.speed_mps-target)<0.4 and abs(target-26.8224)<0.5, "30s steady cruise")
    await run("S", 3)
    check(not car.cruise_active, "service brake cancels cruise")
    car.toggle_cruise()
    await run("X", 3)
    check(not car.cruise_active, "parking brake cancels cruise")
    car.toggle_cruise()
    car.recover()
    await run("", 5)
    check(not car.cruise_active, "recovery cancels cruise")
    road.queue_free()
    await physics_frame
    root.add_child(load("res://track.gd").new())
    await physics_frame
    await spawn(ORIGIN)
    check(road_y(60,174)-road_y(60,166)>0.5, "physical bank")
    check(road_y(-6.2,-12)-road_y(-5.7,-12)>0.1, "raised curb collider")
    check(absf(road_y(-20,-50))<0.1, "level intersection approach")
    check(car.position.distance_to(ORIGIN) < 0.25, "spawn stays put")
    await run("W", 210)
    check(car.position.z < -13 and abs(car.position.x-2.5) < 0.5, "hold lane at speed")
    check(car.wheel_data.size()==4, "four-wheel telemetry")
    var near_stop := -1
    var reverse := -1
    var stop_z := 0.0
    for tick in 250:
        await run("S", 1)
        if car.speed_mps < 0.35 and near_stop == -1:
            near_stop = tick
            stop_z = car.position.z
        if car.gear == -1 and reverse == -1:
            reverse = tick
    print("Stop tick ", near_stop, " reverse tick ", reverse)
    check(near_stop >= 0 and abs(reverse-near_stop-21)<=3, "brief stop before reverse")
    check(car.gear == -1 and car.position.z > stop_z + 1, "continuous S backs up")
    car.toggle_cruise()
    check(not car.cruise_active, "no reverse cruise")
    await run("W", 210)
    check(car.gear != -1 and car.linear_velocity.z < -1, "forward after reversing")
    await run("X", 270)
    check(car.linear_velocity.length() < 0.5, "handbrake stops moving car")
    await spawn(Vector3(120,0.55,-108), PI)
    var peak := 0.0
    for i in 650:
        await run("W", 1)
        peak = maxf(peak, car.position.y)
        if car.position.z > -20:
            break
    print("Grade peak ", peak, " finish ", car.position)
    check(peak > 9 and car.position.z > -20 and abs(car.position.x-120)<1, "ascend 10 m grade")
    await spawn(Vector3(8,0.55,-3))
    check("dirt" in str(car.surface).to_lower(), "dirt shoulder identified")
    await run("W", 60)
    await run("WA", 28)
    await run("W", 135)
    print("Reentry ", car.position, " ", car.surface)
    check(abs(car.position.x)<5.5 and not "dirt" in str(car.surface).to_lower(), "steer back onto pavement")
    car.recover()
    await run("", 30)
    check(car.position.distance_to(ORIGIN)<0.25 and car.linear_velocity.length()<0.25, "recovery clears momentum")
    check(road_y(7.1,-18)>0.6, "roadside post is physical")
    var angle := PI / 8
    for side in [-1,1]:
        check(road_y(60+53*cos(angle),side*(110+53*sin(angle)))>0.7,"inside curve marker")
        check(road_y(60+68*cos(angle),side*(110+68*sin(angle)))>2.4,"outside chevron sign")
    await spawn(Vector3(7.1,0.55,-4))
    await run("W", 205)
    print("Post impact ", car.position)
    check(car.position.z > -18 and car.position.z < -12, "post stops direct impact")
    await spawn(Vector3(-3,0.55,-58))
    await run("W", 320)
    print("Impact ", car.position)
    check(car.position.z > -84 and car.position.z < -68, "obstacle arrests car")
    await spawn(ORIGIN)
    await run("W", 105)
    await run("D", 95)
    print("Turn ", car.position, " facing ", -car.basis.z)
    check(car.position.x>5 and -car.basis.z.x>0.45, "tight right turn")
    print("M1 drive review failures: ", failures)
    quit(int(failures>0))
