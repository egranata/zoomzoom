extends "controls.gd"

func visible_text()->String:
    var labels:=PackedStringArray()
    for label in game.find_children("*","Label",true,false):
        if label.is_visible_in_tree():
            labels.append(label.text.to_upper())
    return "\n".join(labels)

var measured:={}
func fits(label:Label)->bool:
    var box:=label.get_global_rect()
    var width:=label.get_theme_font("font").get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label.get_theme_font_size("font_size")).x
    if not measured.has(label.text):
        print("Measured ",label.text.left(20)," width ",width," box ",box)
        measured[label.text]=true
    return root.get_visible_rect().encloses(box) and width<=box.size.x+1

func snapshot(tag:String, shown:bool):
    var text:=visible_text()
    var credits:=game.district!=null and (shown or paused)
    var ok:=true
    for phrase in ["WASD","HANDBRAKE","CRUISE"]:
        if (phrase in text)!=shown: ok=false
    for phrase in ["OPENSTREETMAP","USGS","USDA"]:
        if (phrase in text)!=credits: ok=false
    if shown: ok=ok and fits(game.hints)
    if credits: ok=ok and fits(game.credit)
    if game.district:
        if shown: ok=ok and fits(game.location_help)
        if game.street_map.visible: ok=ok and not game.street_map.get_global_rect().intersects(game.location_panel.get_global_rect())
        ok=ok and game.location.is_visible_in_tree() and game.location.text.length()>0
        ok=ok and (game.location_help.is_visible_in_tree()==shown)
    ok=ok and "MPH" in text and game.speed.is_visible_in_tree() and game.status.is_visible_in_tree() and game.cluster.is_visible_in_tree()
    ok=ok and not game.speed.text.is_empty() and not game.status.text.is_empty()
    if paused: ok=ok and "ARROW" in text and "MENU" in text
    check(ok,tag)
    if not ok: print("Visible text ",text)

func repeat_press(shown:bool):
    send(KEY_F1,true)
    await wait_ticks(12)
    snapshot("First F1 press toggles once",shown)
    for i in 5:
        send(KEY_F1,true,true)
        await wait_ticks(4)
        snapshot("Held F1 ignores repeat "+str(i),shown)
    send(KEY_F1,false)
    await wait_ticks(3)
    snapshot("Release leaves selection unchanged",shown)

func menu_check():
    var before=visible_text()
    await tap(KEY_F1)
    check(is_instance_valid(game.menu) and before==visible_text() and "OPENSTREETMAP" in before,"F1 ignored on Missoula selector with credits")

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(6)
    game=current_scene
    await menu_check()
    await enter("Circuit")
    snapshot("Track starts with reminders",true)
    await repeat_press(false)
    await hold(KEY_UP,110)
    check(game.car.speed_mps>3 and float(game.speed.text)>0,"Speed updates with reminders hidden")
    await pause_drive()
    snapshot("Track pause still explains navigation",false)
    await tap(KEY_F1)
    check(paused,"F1 did not resume track")
    snapshot("Re-enabled hints during pause",true)
    await tap(KEY_UP)
    await tap(KEY_F1)
    snapshot("Track drive hidden again",false)
    await return_to_menu()
    await choose("Missoula")
    await menu_check()
    await enter("Coffee")
    snapshot("Hidden setting persists in Toole introduction",false)
    await tap(KEY_M)
    await repeat_press(true)
    check(game.street_map.visible and game.preview,"Map and introduction survive F1")
    await tap(KEY_F1)
    snapshot("Preview hidden with map still visible",false)
    await hold(KEY_W,100)
    check(game.street_map.visible and not game.preview and game.car.speed_mps>3,"Drive exits introduction with map still visible")
    snapshot("Road and telemetry retained after moving",false)
    await pause_drive()
    snapshot("City pause restores data notices",false)
    await tap(KEY_F1)
    snapshot("Hints on while paused",true)
    await tap(KEY_F1)
    snapshot("City notices stay despite second paused F1",false)
    check(paused and game.street_map.visible,"No pause or map changes")
    await tap(KEY_RIGHT)
    snapshot("Hidden again on resume",false)
    game.notification(MainLoop.NOTIFICATION_APPLICATION_FOCUS_OUT)
    await wait_ticks(5)
    snapshot("Focus-loss pause restores notices",false)
    await tap(KEY_UP)
    await tap(KEY_M)
    for n in 2:
        send(KEY_F1,true)
        send(KEY_F1,false)
    await wait_ticks(5)
    snapshot("Two quick presses cancel",false)
    check(not game.street_map.visible,"Map closes with hidden reminders")
    await return_to_menu()
    await enter("Brooks")
    snapshot("Hidden setting persists in regular city drive",false)
    await tap(KEY_F1)
    snapshot("Brooks controls and credits restored",true)
    await return_to_menu()
    await enter("Circuit")
    snapshot("Track inherits restored setting",true)
    print("F1 failures ",failures)
    quit(int(failures>0))
