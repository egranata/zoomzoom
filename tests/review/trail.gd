extends "controls.gd"

func point() -> Vector2:
    return Vector2(game.car.position.x,game.car.position.z)

func measure(key: Key, ticks: int) -> float:
    var last := point()
    var path := 0.
    send(key,true)
    for i in ticks:
        await physics_frame
        var p := point()
        path += last.distance_to(p)
        last = p
    send(key,false)
    return path

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(6)
    game=current_scene
    await choose("Elko")
    await choose("ElkoCity")
    await wait_ticks(35)
    var map = game.street_map
    var spawn: Transform3D = game.car.start_transform
    var forward := await measure(KEY_W,250)
    check(not map.visible and forward>20 and absf(map.trip_metres-forward)<.5,"Measured forward travel with map closed %.2f vs %.2f m"%[forward,map.trip_metres])
    await tap(KEY_M)
    check(map.visible and map.trail.size()>=3,"Earlier travel appears when map opens")
    await tap(KEY_ESCAPE)
    var frozen: float = map.trip_metres
    await hold(KEY_R,70)
    await tap(KEY_M)
    check(paused and frozen==map.trip_metres and map.visible,"Pause freezes trip over reset and map keys")
    await tap(KEY_DOWN)
    var before: float = map.trip_metres
    var travel := await measure(KEY_S,350)
    check(game.car.speed_mps< -3 and travel>10 and absf(map.trip_metres-before-travel)<.5,"Brake then reverse measured %.2f vs %.2f m"%[travel,map.trip_metres-before])
    # Simulate crossing a missing coverage cell with a known recovery target.
    var coverage: Dictionary = map.coverage
    map.coverage = {}
    game.has_stop = true
    game.mapped_stop = spawn
    var jump := point().distance_to(Vector2(spawn.origin.x,spawn.origin.z))
    before = map.trip_metres
    await tap(KEY_B)
    map.coverage = coverage
    await wait_ticks(8)
    check(map.trail.size()<=1 and jump>3 and game.car.position.distance_to(spawn.origin)<1 and absf(map.trip_metres-before)<.5,"B excluded %.2f m recovery delta %.2f"%[jump,map.trip_metres-before])
    await hold(KEY_W,150)
    await hold(KEY_R,50)
    check(map.trip_metres>before+5,"Short R press preserves trip")
    await hold(KEY_R,68)
    check(map.trip_metres<.2 and map.trail.size()<=1 and map.visible,"Long R resets distance and visible trail")
    await hold(KEY_W,130)
    var old_map: int = map.get_instance_id()
    await tap(KEY_ESCAPE)
    await tap(KEY_ESCAPE)
    await enter("Brooks")
    check(not is_instance_id_valid(old_map) and game.street_map.trip_metres<.2,"Fresh Montana trip after Elko")
    map=game.street_map
    map.reset_trail(true)
    for i in 4097: map.record_point(Vector2(i*.5,0))
    check(map.trail.size()==512 and map.trail[0].x>500 and map.trail[-1].x>=2046,"Bounded recent samples after 2048 m")
    check(map.trip_metres==2048. and "1.27 mi" in map.trip.text,"Mileage includes discarded samples "+map.trip.text)
    map.reset_trail(false)
    map.record_point(Vector2(25,0))
    check(map.trip_metres==2048. and map.trail.size()==1,"No chord across recovery")
    print("Trip failures ",failures)
    quit(int(failures>0))
