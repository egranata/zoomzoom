extends SceneTree
var game
var failures := 0

func _initialize():
    begin.call_deferred()

func check(value: bool, label: String):
    print("OK " if value else "FAIL ",label)
    failures += int(not value)

func wait_ticks(n:int):
    for i in n: await physics_frame


func cast(p:Vector2, top:float) -> Dictionary:
    var h:float=game.district.elevation(p.x,p.y)
    var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,h+top,p.y),Vector3(p.x,h-3,p.y))
    q.exclude=[game.car.get_rid()]
    return root.world_3d.direct_space_state.intersect_ray(q)

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    await wait_ticks(20)
    game.district.driver=null
    var route=JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[-1]))
    var focus:=Vector2.ZERO
    var misses:=0
    var count:=0
    var total:=0.
    for leg in route:
        var a:=Vector2(leg[0][0],leg[0][1])
        var b:=Vector2(leg[1][0],leg[1][1])
        var n:=ceili(a.distance_to(b))
        total+=a.distance_to(b)
        if a.distance_to(focus)>180:
            focus=a
            game.district.focus(a,true)
            await wait_ticks(3)
        for i in n+1:
            for offset in [.85,1.75,2.6]:
                var p:=a.lerp(b,float(i)/n)-a.direction_to(b).orthogonal()*float(offset)
                var hit:=cast(p,13.)
                count+=1
                if not hit or hit.collider.get_meta("surface","")!="asphalt":
                    if misses<12: print(leg[2]," ",p," ",hit.get("collider"))
                    misses+=1
    check(not misses,"Brooks to Higgins %.2f m %d samples %d misses"%[total,count,misses])
    quit(int(failures>0))
