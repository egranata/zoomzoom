extends SceneTree

const SPAWNS = ["Union","Lake","Fourth","Floating","Mercer","Needle","Wheel"]
const FIXTURES = [Vector2(-188,326),Vector2(424,-689),Vector2(-85,1374),Vector2(4985,3666),Vector2(-36,-173),Vector2(-878,17),Vector2(-400,1743)]
var failures := 0
var game

func _initialize(): run.call_deferred()

func check(ok:bool, label:String):
    if not ok:
        print("FAIL ",label)
        failures += 1

func press(code:Key):
    for state in [true,false]:
        var e:=InputEventKey.new()
        e.physical_keycode=code
        e.keycode=code
        e.pressed=state
        Input.parse_input_event(e)
        Input.flush_buffered_events()

func select(i:int):
    var menu=game.menu
    for id in ["Seattle","Elko","Highway","Seattle",SPAWNS[i]]:
        menu.find_children(id,"Button",true,false)[0].pressed.emit()
    for tick in 6: await process_frame
    check(game.running and game.approach==i and game.district.seattle,"dispatch "+SPAWNS[i])
    var car=game.car
    var d=game.district
    var start:Vector2=Vector2(car.position.x,car.position.z)
    check(start.distance_to(FIXTURES[i])<1,"coordinates "+str(start))
    if "--empty" in OS.get_cmdline_user_args():
        check(paused and game.blocked_spawn and not d.available(start),"missing band, spawn "+str(i))
        press(KEY_UP)
        await physics_frame
        check(paused and d.stream.attempts==0 and not d.stream.stats.mounts,"retry "+str(i))
        press(KEY_ESCAPE)
        await process_frame
        check(not paused and game.menu!=null,"return from failed spawn")
        return
    if "--repair" in OS.get_cmdline_user_args():
        check(paused and game.blocked_spawn and not d.available(start),"damaged band "+str(i))
        # A cache miss should recover on the next retry with a good source.
        d.stream.offline=false
        press(KEY_UP)
        await physics_frame
        check(d.stream.stats.repairs==1 and not game.blocked_spawn,"repair "+str(i))
    check(not paused and d.available(start),"start available")
    for tick in 30: await physics_frame
    check(car.surface=="asphalt","start surface "+str(car.surface))
    press(KEY_M)
    await physics_frame
    check(game.street_map.visible and game.street_map.inside(start),"map")
    var peak:=0.
    var rough:=0
    var initial:Vector3=car.position
    for tick in 220:
        game.pressed="W"
        await physics_frame
        peak=maxf(peak,car.speed_mps)
        if car.surface!="asphalt": rough+=1
    game.pressed=""
    print(SPAWNS[i]," ",initial," to ",car.position," peak ",peak," rough ",rough," ",game.location.text," ",d.stream.stats)
    check(not paused and rough==0 and peak>5 and game.street_map.trip_metres>12,"drive "+SPAWNS[i])
    if i==3:
        await approach_tunnel(d)
        press(KEY_UP)
        check(paused,"unprepared tunnel bypassed")
        await bridge(d)
        press(KEY_ESCAPE)
        await process_frame
        check(game.menu!=null and not paused and not game.tunnel_end,"exit portal stop")
        return
    press(KEY_ESCAPE)
    check(paused,"pause")
    press(KEY_ESCAPE)
    for tick in 3: await process_frame
    check(game.menu!=null and not paused and game.district==null,"return to selector")

func approach_tunnel(d):
    var car=game.car
    var road:=Curve2D.new()
    for p in [Vector2(5912.203,3698.68),Vector2(4057.432,3637.585),Vector2(3677.528,3624.499),Vector2(3634.698,3622.942),Vector2(3564.191,3621.986)]:
        road.add_point(p)
    var rough:=0
    var error:=0.
    var distance:=0.
    var p:=Vector2.ZERO
    for tick in 9000:
        p=Vector2(car.position.x,car.position.z)
        distance=road.get_closest_offset(p)
        if paused or distance>=road.get_baked_length(): break
        var lane=road.sample_baked_with_rotation(distance)
        error=maxf(error,p.distance_to(lane.origin+lane.y*1.75))
        if car.surface!="asphalt": rough+=1
        if error>4: break
        var look=road.sample_baked_with_rotation(distance+18)
        var aim=look.origin+look.y*1.75-p
        var axis:=-Vector2(car.basis.z.x,car.basis.z.z).normalized()
        var steer:float=-atan(5.32*axis.cross(aim)/aim.length_squared())-car.steer
        game.pressed="W" if car.speed_mps<18 else ""
        if absf(steer)>.002: game.pressed+=("A" if steer>0 else "D")
        await physics_frame
    print("Portal ",p," remaining ",road.get_baked_length()-distance," peak error ",error," rough ",rough," surface ",car.surface)
    check(paused and game.tunnel_end and car.surface=="asphalt" and absf(road.get_baked_length()-distance-20)<1 and error<2 and rough==0,"westbound approach")

func bridge(d):
    var p:=Vector2(4057.432,3637.585)
    var a:=Vector2(5912.203,3698.68)
    var b:=Vector2(3677.528,3624.499)
    d.driver=null
    d.focus(p,true)
    await physics_frame
    await physics_frame
    var east:float=d.roads.deck_height(p,"465797046")
    var west:float=d.roads.deck_height(p,"120057489")
    print("Hadley joint ",p," east ",east," west ",west)
    check(absf(east-west)<.15,"deck mismatch")
    var gap:=0.
    var misses:=0
    for lateral in [-5.25,-1.75,1.75,5.25]:
        var last:=INF
        for metre in range(-150,151):
            var axis:=a.direction_to(p) if metre<0 else p.direction_to(b)
            var sample:Vector2=p+axis*metre+axis.orthogonal()*lateral
            var hit=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(sample.x,100,sample.y),Vector3(sample.x,-10,sample.y)))
            if not hit or hit.collider.get_meta("surface","")!="asphalt": misses+=1
            elif is_finite(last): gap=maxf(gap,absf(last-hit.position.y))
            if hit: last=hit.position.y
    print("1204 rays misses ",misses," maximum step ",gap)
    check(not misses and gap<.2,"Hadley joint collision")

func run():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    if "--repair" in OS.get_cmdline_user_args():
        await select(0)
    else:
        for i in [3,1,4,6,0,5,2]: await select(i)
    print("Seattle failures ",failures)
    quit(int(failures>0))
