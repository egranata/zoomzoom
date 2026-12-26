extends SceneTree
# Use a lane 1.75 m to the right of the Montana highway centerline. Points
# are projected PBF vertices either side of the original z=12250 m limit.
const ROAD:=[[ -3088.2,11483.6],[-3007.9502,12115.6178],[-2939.444,12678.9043],
    [-2938.231,12688.8538],[-2837.211,13500.211],[-2757.338,14149.43]]
var keys:={}
var game
var failures:=0

func _initialize(): begin.call_deferred()

func key(k:Key,down:bool):
    if keys.get(k,false)==down: return
    keys[k]=down
    var ev:=InputEventKey.new()
    ev.keycode=k
    ev.physical_keycode=k
    ev.pressed=down
    Input.parse_input_event(ev)
    Input.flush_buffered_events()

func lane(z:float)->Vector2:
    for i in range(1,ROAD.size()):
        var a=ROAD[i-1]
        var b=ROAD[i]
        if z<=b[1]:
            return Vector2(lerpf(a[0],b[0],(z-a[1])/(b[1]-a[1]))-1.75,z)
    return Vector2.INF

func check(ok:bool,message:String):
    print("OK " if ok else "FAIL ",message)
    failures+=int(not ok)

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 25: await physics_frame
    var d=game.district
    var car=game.car
    if "--fallback" in OS.get_cmdline_user_args():
        check(not paused and game.approach==0 and car.position.length()<230 and car.surface=="asphalt","Fallback to core")
        quit(int(failures>0))
        return
    var p:=lane(11900)
    var axis:=p.direction_to(lane(11910))
    d.focus(p,true)
    car.start_transform=Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),Vector3(p.x,d.elevation(p.x,p.y)+.55,p.y))
    car.recover()
    key(KEY_M,true)
    await physics_frame
    key(KEY_M,false)
    for i in 40: await physics_frame
    var last:Vector3=car.position
    var far:=0.
    var crossed:=0
    var reached:=false
    var reverse:=false
    var dirt:=0
    var max_gap:=0.
    var max_error:=0.
    var map_misses:=0
    var ticks:=0
    for i in 25000:
        await physics_frame
        ticks+=1
        if paused: break
        var pos:=Vector2(car.position.x,car.position.z)
        if pos.y>12900: reached=true
        if reached and car.gear==-1: reverse=true
        var step:=last.distance_to(car.position)
        max_gap=maxf(max_gap,step)
        if step>2 or pos.y<11700 or pos.y>13600: break
        if (last.z<12250)!=(pos.y<12250):
            crossed+=1
            print("Crossed ",car.position," gear ",car.gear," HUD ",game.location.text)
        if car.surface!="asphalt": dirt+=1
        var error:=absf(pos.x-lane(pos.y).x)
        max_error=maxf(max_error,error)
        if error>6.: break
        if i%15==0 and (not d.available(pos) or not game.street_map.inside(pos) or not "93" in game.location.text):
            if map_misses<4: print("Unmapped ",pos," ",game.location.text)
            map_misses+=1
        last=car.position
        far=maxf(far,pos.y)
        if reverse and pos.y<12000: break
        var fwd:=-Vector2(car.basis.z.x,car.basis.z.z).normalized()
        var aim:=lane(pos.y+(-12 if reverse else 18))-(pos-fwd*1.33)
        var steer:float=-atan(2*2.66*fwd.cross(aim)/aim.length_squared())-car.steer
        key(KEY_W,not reached and car.speed_mps<21.)
        key(KEY_S,reached)
        key(KEY_A,steer>.002)
        key(KEY_D,steer<-.002)
    for k in keys.keys(): key(k,false)
    print("Ticks ",ticks," farthest z ",far," last ",car.position," largest step ",max_gap," m, lane error ",max_error)
    if "--blocked" in OS.get_cmdline_user_args():
        check(paused and far>=12104 and far<12107 and car.surface=="asphalt" and not d.available(game.blocked_at),"Pause on entering uncached region")
        var at:Vector3=car.position
        key(KEY_UP,true)
        await physics_frame
        key(KEY_UP,false)
        check(paused and at==car.position and "SCENERY" in game.banner.text,"Missing retry remains paused")
        if "--blocked-return" in OS.get_cmdline_user_args():
            key(KEY_B,true)
            for i in 25: await physics_frame
            key(KEY_B,false)
            print("B from blocked ",at," to ",car.position," paused ",paused," blocked ",game.blocked_at," surface ",car.surface)
            check(not paused and not game.blocked_at.is_finite() and at.distance_to(car.position)<175 and car.position.z<12250 and car.surface=="asphalt","B returns locally from failed retry")
        if "--repair-fixture" in OS.get_cmdline_user_args():
            var bytes=FileAccess.get_file_as_bytes("res://m3/pack/3.bin")
            var f=FileAccess.open("user://m3/"+d.stream.manifest.bands["3"].sha+".bin",FileAccess.WRITE)
            f.store_buffer(bytes)
            f.close()
            key(KEY_UP,true)
            for i in 80: await physics_frame
            key(KEY_UP,false)
            check(not paused and car.position.z>at.z+15 and car.surface=="asphalt","Repaired cache permits continuation")
        quit(int(failures>0))
        return
    check(reached and reverse and crossed==2 and car.position.z<12000,"Out and back across old limit")
    check(dirt==0 and max_gap<2 and max_error<2,"No dirt, teleport or lane departure, dirt ticks "+str(dirt))
    check(map_misses==0 and game.street_map.visible,"Continuous map and road name")
    print("Stream ",d.stream.stats)
    quit(int(failures>0))
