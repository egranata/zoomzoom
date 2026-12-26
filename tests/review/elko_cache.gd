extends "controls.gd"

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(25)
    game=current_scene
    var args=OS.get_cmdline_user_args()
    var p:=Vector2(-37,47)
    var d=game.district
    var stream=d.stream
    print("Cache stats ",stream.stats," sha ",stream.manifest.bands["-1_0"].sha)
    if "--missing" in args:
        check(paused and game.blocked_spawn and not d.available(p),"Blocked on missing downtown chunk")
        await tap(KEY_B)
        await tap(KEY_UP)
        check(paused and not d.available(p),"Neither back nor retry bypasses missing spawn")
        await tap(KEY_ESCAPE)
        check(not paused and is_instance_valid(current_scene.menu),"Escape returns to launcher")
    else:
        check(not paused and d.available(p) and game.car.surface=="asphalt","Elko downtown active")
        if "--warm" in args: check(stream.stats.hits>0 and not stream.stats.bytes,"Offline cache only")
        if "--repaired" in args: check(stream.stats.repairs==1,"Repaired one damaged chunk")
    print("Cache review failures ",failures)
    quit(int(failures>0))
