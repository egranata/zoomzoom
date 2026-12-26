extends SceneTree
const LANDMARKS={
    "Limits": Vector2(-836.21,423.69),
    "XXX": Vector2(3613.4,-4271.8),
    "Coffee": Vector2(2816.35,-4622.14),
    "Brooks": Vector2.ZERO,
    "Bridge": Vector2(3262,-3459),
    "Lolo": Vector2(-3257,10099)
}
var game
var failures:=0

func _initialize():
    begin.call_deferred()

func check(value:bool,note:String):
    print("OK " if value else "FAIL ",note)
    if not value: failures+=1

func wait_ticks(ticks:int):
    for i in ticks: await physics_frame

func button(id:String):
    var candidates=game.menu.find_children(id,"Button",true,false)
    for button_node in candidates:
        if button_node.is_visible_in_tree(): return button_node
    return null

func click(at:Vector2):
    var move:=InputEventMouseMotion.new()
    move.position=at
    move.global_position=at
    root.push_input(move,true)
    for state in [true,false]:
        var event:=InputEventMouseButton.new()
        event.position=at
        event.global_position=at
        event.button_index=MOUSE_BUTTON_LEFT
        event.pressed=state
        root.push_input(event,true)

func choose(id:String, repeat_click:=false):
    var target=button(id)
    if not target:
        check(false,"Missing visible action "+id)
        return
    var box:Rect2=target.get_global_rect()
    check(not target.disabled and box.has_area() and root.get_visible_rect().encloses(box),id+" in bounds "+str(box))
    click(box.get_center())
    if repeat_click: click(box.get_center())
    await wait_ticks(4)

func hold(key:Key,ticks:int):
    for state in [true,false]:
        var ev:=InputEventKey.new()
        ev.physical_keycode=key
        ev.keycode=key
        ev.pressed=state
        Input.parse_input_event(ev)
        Input.flush_buffered_events()
        await wait_ticks(ticks if state else 5)

func test_preview(selected:String):
    var origin:Vector3=game.car.position
    var view:Vector3=game.camera.global_position
    check(game.preview and game.camera.fov<50 and "W to drive" in game.location_help.text,"Preview prompts before motion")
    await hold(KEY_M,2)
    check(game.preview and game.street_map.visible,"Map does not cancel preview")
    await hold(KEY_UP if selected=="XXX" else KEY_W,125)
    print("Movement ",game.car.position.distance_to(origin)," m")
    check(not game.preview and view.distance_to(game.camera.global_position)>3 and game.camera.fov>=60,"Driving restores chase camera")
    check(game.car.position.distance_to(origin)>3 and game.car.surface=="asphalt","Forward progress on pavement")
    await hold(KEY_R,65)
    check(game.preview and game.car.position.distance_to(origin)<1,"Recover restores preview")
    await hold(KEY_C,2)
    check(not game.preview and game.overhead,"Camera switch exits preview")

func begin():
    var id_to_click:=OS.get_cmdline_user_args()[-1]
    var selected:=id_to_click.trim_suffix("Pin").trim_suffix("Dot")
    var before:=Time.get_ticks_msec()
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    await wait_ticks(5)
    print("Menu startup ms ",Time.get_ticks_msec()-before," viewport ",root.get_visible_rect())
    check(is_instance_valid(game.menu) and not game.district and not game.car,"Waits for selection without a world")
    if failures: quit(1); return
    click(Vector2(2,2))
    await wait_ticks(2)
    check(not game.car,"Outside click ignored")
    await choose("Missoula")
    for id in LANDMARKS: check(button(id)!=null,"Missoula offers "+id)
    await choose("Track")
    check(button("Circuit")!=null and button("Limits")==null,"Track hides city choices")
    if selected!="Circuit":
        await choose("Missoula")
        check(button("Circuit")==null,"Switch back hides track choice")
    await choose(id_to_click,true)
    for i in 1000:
        if game.car: break
        await physics_frame
    await wait_ticks(40)
    check(is_instance_valid(game.car) and game.running,"Double click entered drive")
    if not game.car: quit(1); return
    check(game.find_children("*","RigidBody3D",true,false).size()==1,"Single vehicle")
    check(game.car.surface=="asphalt","Start on pavement")
    if selected=="Circuit":
        check(not game.district,"Circuit has no city")
    else:
        var p:=Vector2(game.car.position.x,game.car.position.z)
        var forward:=-Vector2(game.car.basis.z.x,game.car.basis.z.z)
        var distance:=p.distance_to(LANDMARKS[selected])
        print("Position ",p," distance ",distance," HUD ",game.location.text," forward ",forward)
        check(distance<(215 if selected=="Brooks" else 160),"Near selected destination")
        if selected in ["XXX","Coffee","Limits"]:
            check(forward.dot(p.direction_to(LANDMARKS[selected]))>.4 or distance<20,"Facing destination")
            check({"XXX":"HIGGINS","Coffee":"TOOLE","Limits":"93"}[selected] in game.location.text.to_upper(),"Road name")
        if selected in ["XXX","Coffee"]:
            await test_preview(selected)
        elif selected=="Limits":
            var signs=game.district.find_children("*","Label3D",true,false)
            check(signs.any(func(node):return node.text=="CITY LIMIT" and Vector2(node.global_position.x,node.global_position.z).distance_to(LANDMARKS["Limits"])<18),"City limits sign by crossing")
    print("Menu failures ",failures)
    quit(int(failures>0))
