extends "scenery_menu.gd"

func send(key:Key,down:bool,repeat:=false):
    var event:=InputEventKey.new()
    event.physical_keycode=key
    event.keycode=key
    event.pressed=down
    event.echo=repeat
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func tap(key:Key):
    send(key,true)
    send(key,false)
    await wait_ticks(5)

func check_hud():
    var legacy:=[]
    var hotkeys:=RegEx.new()
    hotkeys.compile("(?i)([1-9]\\s*[-–]\\s*[1-9]|[1-9]\\s+(Brooks|Lolo|Downtown|US 93))")
    for item in game.find_children("*","Label",true,false):
        if item.is_visible_in_tree() and hotkeys.search(item.text): legacy.append(item.text)
    check(legacy.is_empty(),"No numbered start hints "+str(legacy))
    if game.district:
        check(game.location.is_visible_in_tree() and game.location.text.length()>3,"Road label retained "+game.location.text)

func enter(id:String):
    game=current_scene
    if id=="Circuit": await choose("Track")
    else: await choose("Missoula")
    await choose(id)
    await wait_ticks(35)
    game=current_scene
    check(game.running and is_instance_valid(game.car) and not paused,"Active drive "+id)
    check(not game.overhead and game.turn_signal==0 and not game.car.cruise_active,"No state inherited")
    check(not is_instance_valid(game.street_map) or not game.street_map.visible,"Map initially closed")
    check(root.find_children("*","Camera3D",true,false).size()==1 and root.find_children("*","RigidBody3D",true,false).size()==1,"One camera and one car")
    check_hud()

func pause_drive():
    await tap(KEY_ESCAPE)
    check(paused,"Escape paused")
    var p:Vector3=game.car.position
    await wait_ticks(28)
    check(paused and p.distance_to(game.car.position)<.001,"Paused pose stationary")
    print("Pause prompt ",game.banner.text)
    var help:String=game.banner.text.to_upper()
    check("ARROW" in help and "ESC" in help and "MENU" in help and not "ESC TO RESUME" in help,"Pause prompt matches controls")
    await tap(KEY_W)
    await tap(KEY_C)
    send(KEY_DOWN,true,true)
    await wait_ticks(4)
    send(KEY_DOWN,false)
    check(paused and game.car.position.distance_to(p)<.001,"W, C and repeated arrow leave drive paused")

func digits():
    var origin:Transform3D=game.car.start_transform
    var car_id:int=game.car.get_instance_id()
    var selection:int=game.approach
    var off:=[]
    var when_paused:=paused
    for key in [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,
                KEY_KP_1,KEY_KP_2,KEY_KP_3,KEY_KP_4,KEY_KP_5,KEY_KP_6,KEY_KP_7,KEY_KP_8,KEY_KP_9]:
        var p:Vector3=game.car.position
        send(key,true)
        await wait_ticks(2)
        send(key,false)
        await wait_ticks(2)
        if paused!=when_paused or game.car.get_instance_id()!=car_id or game.approach!=selection or game.car.start_transform!=origin:
            off.append(OS.get_keycode_string(key))
        elif game.car.position.distance_to(p)>(.001 if when_paused else 1.) or (not when_paused and game.car.speed_mps<1.):
            off.append(OS.get_keycode_string(key))
    check(off.is_empty(),("Paused" if when_paused else "Driving")+" top row and keypad unchanged, violations "+str(off))

func return_to_menu():
    var old_car:int=game.car.get_instance_id()
    var old_district:int=game.district.get_instance_id() if game.district else 0
    await pause_drive()
    send(KEY_ESCAPE,true)
    await wait_ticks(6)
    send(KEY_ESCAPE,true,true)
    await wait_ticks(5)
    send(KEY_ESCAPE,false)
    await wait_ticks(4)
    game=current_scene
    check(not paused and is_instance_valid(game.menu),"Second Escape returned to menu")
    check(not is_instance_id_valid(old_car) and (not old_district or not is_instance_id_valid(old_district)),"Previous drive released")
    check(root.find_children("*","Camera3D",true,false).is_empty(),"No hidden drive camera")

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(6)
    game=current_scene
    if "--exit-only" in OS.get_cmdline_user_args():
        check(is_instance_valid(game.menu),"At startup menu")
    else:
        if is_instance_valid(game.menu): await enter("Circuit")
        else: check(game.running,"Direct CLI drive")
        send(KEY_UP,true)
        await wait_ticks(110)
        send(KEY_ESCAPE,true)
        await wait_ticks(12)
        send(KEY_ESCAPE,true,true)
        await wait_ticks(25)
        send(KEY_ESCAPE,false)
        await wait_ticks(12)
        check(paused and game.running,"Holding accelerator through Escape does not unpause")
        send(KEY_UP,false)
        await wait_ticks(3)
        await tap(KEY_UP)
        check(not paused,"Fresh up resumes")
        for key in [KEY_LEFT,KEY_RIGHT,KEY_DOWN]:
            await pause_drive()
            await tap(key)
            check(not paused,"Fresh arrow resumes "+OS.get_keycode_string(key))
        await tap(KEY_Q)
        await tap(KEY_C)
        await return_to_menu()
        await enter("Circuit")
        for n in 2:
            send(KEY_ESCAPE,true)
            send(KEY_ESCAPE,false)
        await wait_ticks(8)
        check(is_instance_valid(game.menu) and not paused,"Two distinct quick Escape taps in the same frame")
        for id in ["Coffee","Brooks","Circuit"]:
            await enter(id)
            await pause_drive()
            await digits()
            await hold(KEY_UP,90)
            check(not paused and game.car.speed_mps>1. and not game.preview,"Arrow resumes driving from "+id)
            check_hud()
            if game.district: await tap(KEY_M)
            await digits()
            var spawn:Vector3=game.car.start_transform.origin
            check(game.car.position.distance_to(spawn)>3,"Drove away before recovery")
            await hold(KEY_R,65)
            check(game.car.position.distance_to(spawn)<.5 and abs(game.car.speed_mps)<1,"R still resets selected start")
            if game.district: check(game.street_map.visible,"Map remains open through recovery")
            await tap(KEY_Q)
            await tap(KEY_C)
            await return_to_menu()
    if failures:
        print("Control failures ",failures)
        quit(1)
        return
    print("PASS before menu Escape")
    send(KEY_ESCAPE,true)
    physics_frame.connect(exit_deadline)

var frames_left:=10
func exit_deadline():
    frames_left-=1
    if frames_left<=0:
        print("FAIL menu Escape did not quit")
        quit(1)
