extends "controls.gd"

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(6)
    game=current_scene
    var starts=[
        ["ElkoEast",Vector2(-18894,13203)],
        ["ElkoCity",Vector2(-37,47)],
        ["South",Vector2(-2893,13095)],
        ["ElkoWest",Vector2(18455,-12970)],
        ["Brooks",Vector2(-165,91)],
        ["ElkoHills",Vector2(3995,-5472)]]
    for item in starts:
        var start:String=item[0]
        var nv:=start.begins_with("Elko")
        await choose("Elko" if nv else ("Missoula" if start=="Brooks" else "Highway"))
        await choose(start)
        await wait_ticks(35)
        game=current_scene
        if not game.running or paused:
            check(false,"Failed activation "+start)
            break
        var origin:Vector3=game.car.position
        var point:=Vector2(origin.x,origin.z)
        var d=game.district
        check(point.distance_to(item[1])<3 and d.elko==nv and d.available(point) and game.street_map.inside(point),"Region and coverage "+start)
        check(game.credit.visible and "OPENSTREETMAP" in game.credit.text.to_upper() and ("USDA" in game.credit.text)!=nv,"Region credits")
        check(game.location.text.length()>0,"Current location "+game.location.text)
        if nv and start!="ElkoCity": check("80" in game.location.text,"I-80 ref")
        await tap(KEY_M)
        send(KEY_W,true)
        var dirt:=0
        for i in 215:
            if game.car.surface!="asphalt": dirt+=1
            await physics_frame
        send(KEY_W,false)
        print(start," ",origin," to ",game.car.position," dirt ticks ",dirt," road ",game.location.text)
        check(not paused and game.car.position.distance_to(origin)>15 and dirt==0 and game.street_map.visible,"Roll "+start)
        send(KEY_R,true)
        await wait_ticks(70)
        send(KEY_R,false)
        check(game.car.position.distance_to(origin)<1,"Recover "+start)
        await tap(KEY_ESCAPE)
        await tap(KEY_ESCAPE)
        game=current_scene
        check(is_instance_valid(game.menu) and not paused,"Return "+start)
    print("Start failures ",failures)
    quit(int(failures>0))
