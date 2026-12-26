extends "m3_drive.gd"
var traces
var d

func follow(name:String,vertices:Array):
    var line:=Curve2D.new()
    line.bake_interval=1.
    var last:=Vector2.INF
    for v in vertices:
        var p:=Vector2(v[0],v[1])
        if p.distance_to(last)>.02: line.add_point(p)
        last=p
    var length:=line.get_baked_length()
    var start:=line.sample_baked(0)
    var axis:=start.direction_to(line.sample_baked(8))
    var car=game.car
    d.driver=null
    game.set_physics_process(false)
    d.focus(start,true)
    var h:float=d.elevation(start.x,start.y)
    var query=PhysicsRayQueryParameters3D.create(Vector3(start.x,h+12,start.y),Vector3(start.x,h-3,start.y))
    for i in 3: await physics_frame
    var hit=root.world_3d.direct_space_state.intersect_ray(query)
    if hit: h=hit.position.y
    car.start_transform=Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),Vector3(start.x,h+.55,start.y))
    car.recover()
    for i in 30: await physics_frame
    game.set_physics_process(true)
    d.driver=car
    var dirt:=0
    var worst:=0.
    var step:=0.
    var offset:=0.
    var missing:=0
    last=start
    for i in ceili(60*length/10)+400:
        await physics_frame
        var p:=Vector2(car.position.x,car.position.z)
        offset=line.get_closest_offset(p)
        var current:=line.sample_baked(offset)
        worst=maxf(worst,current.distance_to(p))
        step=maxf(step,p.distance_to(last))
        if car.surface!="asphalt": dirt+=1
        if not d.available(p) or not game.street_map.inside(p): missing+=1
        if offset>length-14 or worst>4 or paused or step>2: break
        var fwd:=-Vector2(car.basis.z.x,car.basis.z.z).normalized()
        var aim:=line.sample_baked(offset+13.)-(p-fwd*1.33)
        var steer:float=-atan(2*2.66*fwd.cross(aim)/aim.length_squared())-car.steer
        key(KEY_W,car.speed_mps<19.)
        key(KEY_A,steer>.002)
        key(KEY_D,steer<-.002)
        last=p
    for k in keys.keys(): key(k,false)
    print(name," ",offset,"/",length," max error ",worst," step ",step," dirt ",dirt," missing ",missing," last ",car.position," HUD ",game.location.text)
    check(offset>length-14 and step<2 and worst<1.8 and not paused and not dirt and not missing,name)

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 20: await physics_frame
    d=game.district
    check(d and d.elko and d.stream.grid,"Elko loaded")
    traces=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[-1]))
    await follow("east exit",traces.east.points.slice(186,190)+traces.ramp14330075.points)
    await follow("west entrance",traces.ramp133443392.points+traces.west.points.slice(96,101))
    await follow("east grid",traces.east.points.slice(209,220))
    await follow("west grid",traces.west.points.slice(52,58))
    print("Grid cache ",d.stream.stats)
    quit(int(failures>0))
