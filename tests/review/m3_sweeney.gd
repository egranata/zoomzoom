extends "m3_drive.gd"

# From OSM way 5794915, 70 m east of x=-4250, looking west.
func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 30: await physics_frame
    var d=game.district
    var car=game.car
    var original:Transform3D=car.start_transform
    var p:=Vector2(-4180,25181.12)
    d.driver=null
    game.set_physics_process(false)
    d.focus(p,true)
    car.start_transform=Transform3D(Basis(Vector3.UP,PI/2+.003),Vector3(p.x,d.elevation(p.x,p.y)+.55,p.y))
    car.recover()
    for i in 30: await physics_frame
    d.driver=car
    game.set_physics_process(true)
    car.start_transform=original
    var last:Vector3=car.position
    var far:=last.x
    var dirt:=0
    var bad_labels:=0
    var elapsed:=0
    var reversing:=false
    var max_step:=0.
    key(KEY_M,true)
    await physics_frame
    key(KEY_M,false)
    for i in 6000:
        await physics_frame
        var at:Vector3=car.position
        var step:=at.distance_to(last)
        max_step=maxf(step,max_step)
        elapsed+=1
        if step>2 or paused: break
        if at.x< -4450: reversing=true
        if reversing and at.x> -4200: break
        if car.surface!="asphalt": dirt+=1
        if i%30==0 and not "Sweeney Creek Loop" in game.location.text:
            bad_labels+=1
        far=minf(far,at.x)
        key(KEY_W,not reversing and car.speed_mps<14)
        key(KEY_S,reversing)
        last=at
    key(KEY_W,false)
    key(KEY_S,false)
    print("Westmost x ",far," last ",car.position," elapsed ",elapsed," step ",max_step," dirt ",dirt," label misses ",bad_labels)
    check(not paused and max_step<2 and far< -4450 and car.position.x> -4200,"West then reverse across former edge")
    check(dirt==0 and bad_labels==0 and game.street_map.visible,"Surface and street label retained")
    check(not game.blocked_at.is_finite(),"No missing-strip state")
    var at_old_site:Vector3=car.position
    key(KEY_R,true)
    for i in 52: await physics_frame
    check(car.position.distance_to(at_old_site)<25,"Brief R has no effect")
    for i in 20: await physics_frame
    key(KEY_R,false)
    check(car.position.distance_to(original.origin)<2 and car.surface=="asphalt","Held R restores original launch point")
    quit(int(failures>0))
