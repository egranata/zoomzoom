extends "m3_drive.gd"

func place(at:Vector2,east:bool):
    var car=game.car
    var d=game.district
    var launch:Transform3D=car.start_transform
    d.driver=null
    game.set_physics_process(false)
    d.focus(at,true)
    car.start_transform=Transform3D(Basis(Vector3.UP,(-1 if east else 1)*PI/2),Vector3(at.x,d.elevation(at.x,at.y)+.55,at.y))
    car.recover()
    for i in 20: await physics_frame
    car.start_transform=launch
    d.driver=car
    game.set_physics_process(true)
    for i in 12: await physics_frame
    check(not paused and car.position.distance_to(Vector3(at.x,d.elevation(at.x,at.y)+.55,at.y))<3,"Fixture at "+str(at))

func edge(at:Vector2,east:bool):
    await place(at,east)
    var car=game.car
    var turned:=false
    var limit:=25600 if east else -28800
    key(KEY_W,true)
    for i in 1000:
        await physics_frame
        if paused or absf(at.x-car.position.x)>175: break
        if (car.basis.z.x>.7 if east else car.basis.z.x<-.7):
            turned=true
            break
    key(KEY_W,false)
    print("DEM edge ",limit," after ",car.position," facing ",-car.basis.z)
    check(turned and not paused and absf(car.position.x-limit)<130,"Local turn at DEM edge "+str(limit))

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 30: await physics_frame
    var car=game.car
    var start:Vector3=car.position
    await place(Vector2(-3290,25100),true)
    var last:=Vector3.INF
    var step:=0.
    var last_mapped:=Vector3.INF
    key(KEY_W,true)
    for i in 1400:
        await physics_frame
        if last.is_finite(): step=maxf(step,last.distance_to(car.position))
        last=car.position
        if paused or step>2: break
        if game.street_map.inside(Vector2(last.x,last.z)): last_mapped=last
        if last.x> -3125: break
    key(KEY_W,false)
    print("Last mapped ",last_mapped," then ",last," step ",step," HUD ",game.location_help.text)
    check(last_mapped.is_finite() and last.x> -3125 and not paused and step<2 and not game.street_map.inside(Vector2(last.x,last.z)),"Free travel across mapped edge")
    key(KEY_B,true)
    for i in 10: await physics_frame
    key(KEY_B,false)
    print("B destination ",car.position)
    check(not paused and last_mapped.distance_to(car.position)<35 and game.street_map.inside(Vector2(car.position.x,car.position.z)),"B restores nearby mapped position")
    await edge(Vector2(25520,-71200),true)
    await edge(Vector2(-28720,-16400),false)
    key(KEY_R,true)
    for i in 72: await physics_frame
    key(KEY_R,false)
    check(car.position.distance_to(start)<2,"R from outside coverage restores original launch")
    quit(int(failures>0))
