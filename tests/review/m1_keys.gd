extends SceneTree
# Simulate hardware key events separately from the command replay path.
func _initialize():
    begin.call_deferred()

func send(key: Key, down: bool):
    var event := InputEventKey.new()
    event.physical_keycode = key
    event.keycode = key
    event.pressed = down
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func wait_ticks(n: int):
    for i in n:
        await physics_frame

func begin():
    var game = load("res://main.tscn").instantiate()
    root.add_child(game)
    await wait_ticks(30)
    send(KEY_W,true)
    await wait_ticks(160)
    send(KEY_W,false)
    print("W drive: ", game.car.position)
    if game.car.position.z > -8:
        quit(1)
        return
    send(KEY_C,true)
    send(KEY_C,false)
    await wait_ticks(4)
    if not game.overhead:
        quit(1)
        return
    game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
    await wait_ticks(5)
    var pos: Vector3 = game.car.position
    await wait_ticks(60)
    if not paused or pos != game.car.position:
        quit(1)
        return
    send(KEY_UP,true)
    send(KEY_UP,false)
    await wait_ticks(4)
    if paused:
        quit(1)
        return
    send(KEY_R,true)
    await wait_ticks(50)
    send(KEY_R,false)
    await wait_ticks(5)
    if game.car.position.z > -8:
        quit(1)
        return
    send(KEY_R,true)
    await wait_ticks(70)
    send(KEY_R,false)
    print("R after focus pause: ",game.car.position)
    check(absf(game.car.position.z)<.1, "sustained reset")
    await tap(KEY_F)
    check(not game.car.cruise_active and not game.cluster.target, "no stationary cruise")
    send(KEY_UP,true)
    await wait_ticks(130)
    send(KEY_UP,false)
    check(game.car.speed_mps > 5, "up arrow drives")
    send(KEY_F,true)
    await wait_ticks(20)
    send(KEY_F,false)
    var target: float = game.car.cruise_speed
    check(game.car.cruise_active and target>5 and game.cluster.target==roundi(target/.44704), "held F latches target mph once")
    send(KEY_Q,true)
    await wait_ticks(3)
    var flashing := 0
    var synced := true
    for i in 80:
        if game.flash: flashing += 1
        var left_on: bool = game.compact.indicators[0].emission_energy_multiplier>0
        var right_on: bool = game.compact.indicators[1].emission_energy_multiplier>0
        synced = synced and game.turn_signal==-1 and left_on==game.flash and not right_on and game.cluster.arrow==(-1 if left_on else 0)
        await physics_frame
    send(KEY_Q,false)
    check(synced and flashing == 40, "two full left flash cycles on body and HUD")
    await tap(KEY_E)
    check(game.turn_signal==1 and game.compact.indicators[1].emission_energy_multiplier>0 and game.cluster.arrow==1, "switch right")
    await tap(KEY_E)
    check(game.turn_signal==0 and game.cluster.arrow==0, "same key cancels")
    await tap(KEY_F)
    check(not game.car.cruise_active and game.cluster.target==0, "second F cancels")
    await tap(KEY_F)
    send(KEY_SPACE,true)
    await wait_ticks(5)
    check(game.cluster.parking and not game.cluster.target and game.car.parking, "space illuminates parking and clears cruise")
    send(KEY_SPACE,false)
    await wait_ticks(5)
    check(not game.cluster.parking, "release clears parking display")
    await tap(KEY_F)
    send(KEY_DOWN,true)
    await wait_ticks(3)
    check(not game.car.cruise_active and not game.cluster.target, "down cancels cruise")
    await wait_ticks(180)
    send(KEY_DOWN,false)
    check(game.car.gear<0 and game.car.speed_mps < -1, "held down reverses")
    for direction in [-1,1]:
        send(KEY_R,true)
        await wait_ticks(65)
        send(KEY_R,false)
        send(KEY_UP,true)
        await wait_ticks(100)
        send(KEY_UP,false)
        await tap(KEY_Q if direction<0 else KEY_E)
        var key := KEY_LEFT if direction < 0 else KEY_RIGHT
        send(key,true)
        await wait_ticks(25)
        send(key,false)
        check(game.car.steer*direction < -0.08 and game.turn_signal==direction, "arrow steering and signaling")
        await wait_ticks(60)
        check(game.turn_signal==0 and game.cluster.arrow==0, "auto cancel on straightening")
    quit(int(failures>0))

var failures := 0

func check(ok: bool, name: String):
    print("OK " if ok else "FAILED ",name)
    if not ok: failures+=1

func tap(key: Key):
    send(key,true)
    send(key,false)
    await wait_ticks(4)
