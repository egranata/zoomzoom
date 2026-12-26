extends "controls.gd"

func begin():
    change_scene_to_file("res://main.tscn")
    await wait_ticks(6)
    game=current_scene
    var points={"South":Vector2(-2893,13095),"Polson":Vector2(-8493,-95209),"North":Vector2(-5281,-11461),"Hamilton":Vector2(-8913,65039)}
    for start in points:
        await choose("Highway")
        await choose(start)
        await wait_ticks(35)
        game=current_scene
        if not game.running:
            check(false,"Could not start "+start)
            break
        if paused:
            check(false,"Unexpected blocked start "+start)
            break
        var origin:Vector3=game.car.position
        var p:=Vector2(origin.x,origin.z)
        check(p.distance_to(points[start])<2. and game.district.available(p) and game.street_map.inside(p),"Coverage "+start)
        await tap(KEY_M)
        send(KEY_W,true)
        var dirt:=0
        for i in 215:
            if game.car.surface!="asphalt": dirt+=1
            await physics_frame
        send(KEY_W,false)
        print(start," ",origin," to ",game.car.position," surface ",game.car.surface," dirt ticks ",dirt," road ",game.location.text)
        check(not paused and game.car.position.distance_to(origin)>15 and dirt==0 and game.street_map.visible,"Roll "+start)
        send(KEY_R,true)
        await wait_ticks(70)
        send(KEY_R,false)
        check(game.car.position.distance_to(origin)<1,"Recover "+start)
        await tap(KEY_ESCAPE)
        await tap(KEY_ESCAPE)
        game=current_scene
        check(is_instance_valid(game.menu) and not paused,"Return "+start)
    quit(int(failures>0))
