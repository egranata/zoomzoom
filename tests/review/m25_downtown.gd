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

# Move the test fixture directly to stress the streamer. Players
# select a new location only by ending the drive at the launcher.
func place_fixture(index:int,frames:=10):
    game.approach=index
    game.car.start_transform=game.district.spawn(index)
    game.car.recover()
    game.heading=-game.car.start_transform.basis.z
    await wait_ticks(frames)

func tap(key:Key,frames:=10):
    for state in [true,false]:
        var event := InputEventKey.new()
        event.physical_keycode=key
        event.keycode=key
        event.pressed=state
        Input.parse_input_event(event)
        Input.flush_buffered_events()
    await wait_ticks(frames)

func cast(p:Vector2, top:float) -> Dictionary:
    var h:float=game.district.elevation(p.x,p.y)
    var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,h+top,p.y),Vector3(p.x,h-3,p.y))
    q.exclude=[game.car.get_rid()]
    return root.world_3d.direct_space_state.intersect_ray(q)

func audit_bridge():
    var count:=0
    var gaps:=0
    var rails:=0
    for r in game.district.data.roads:
        if r.id!="164017663": continue
        var prior={}
        for i in range(1,r.points.size()):
            var a:=Vector2(r.points[i-1][0],r.points[i-1][1])
            var b:=Vector2(r.points[i][0],r.points[i][1])
            var steps:=ceili(a.distance_to(b))
            for j in steps+1:
                if j==steps/2:
                    var mid:=a.lerp(b,.5)
                    var base:=cast(mid,13.)
                    if base:
                        for direction in [-1.,1.]:
                            var side:=a.direction_to(b).orthogonal()*float(direction)
                            var eye:Vector3=base.position+Vector3.UP*.7
                            var ray:=PhysicsRayQueryParameters3D.create(eye,eye+Vector3(side.x,0.,side.y)*10.)
                            ray.exclude=[game.car.get_rid()]
                            var barrier:=root.world_3d.direct_space_state.intersect_ray(ray)
                            if barrier and barrier.collider.name.begins_with("Guardrails"): rails+=1
                            else: print("Missing railing ",mid,side,barrier)
                for offset in [-4.3,-3.5,-2.6,-1.75,-.85,0.,.85,1.75,2.6,3.5,4.3]:
                    var p:=a.lerp(b,float(j)/steps)+a.direction_to(b).orthogonal()*float(offset)
                    var hit:=cast(p,13.)
                    count+=1
                    if not hit or hit.collider.get_meta("surface","")!="asphalt" or absf(hit.position.y-prior.get(offset,hit.position.y))>.17:
                        if gaps<5: print("Gap or step ",p,hit)
                        gaps+=1
                    if hit: prior[offset]=hit.position.y
        check(rails==2*(r.points.size()-1),"Bridge railing hits %d"%rails)
    check(count>500 and gaps==0,"Higgins paved samples %d failures %d"%[count,gaps])

func audit_landmarks():
    var expected={"112540284":31.4,"112540283":24.38,"767445681":26.5,"124767159":15.,"671009338":10.5}
    for b in game.district.data.buildings:
        if not expected.has(b.id): continue
        var center:=Vector2.ZERO
        for p in b.points: center+=Vector2(p[0],p[1])
        center/=b.points.size()
        var height:=0.
        for pt in b.points:
            var sample:=Vector2(pt[0],pt[1]).lerp(center,.12)
            var hit:=cast(sample,55.)
            if hit and "Buildings" in hit.collider.name:
                height=maxf(height,hit.position.y-game.district.elevation(sample.x,sample.y))
        check(absf(height-expected[b.id])<2.,"Roof "+b.tags.name+" "+str(height))
        expected.erase(b.id)
    check(expected.is_empty(),"All five downtown landmarks loaded")
    var words:=[]
    for label in game.district.find_children("*","Label3D",true,false): words.append(label.text.to_upper())
    check("THE WILMA" in words and "FLORENCE" in words,"Higgins signage")

func interrupt_streaming():
    var d=game.district
    var busy:=0
    var partial:=0
    var building:=0
    # Interrupt different stages, including before the first downtown queue drains.
    for key in [KEY_9,KEY_5,KEY_8,KEY_3,KEY_6,KEY_7,KEY_4,KEY_9,KEY_8,KEY_1,KEY_7]:
        await place_fixture(key-KEY_1,3)
        var index:int=key-KEY_1
        var actual:=Vector2(game.car.position.x,game.car.position.z)
        if not d.pending.is_empty() or not d.roads.pending.is_empty(): busy+=1
        if d.roads.loading: partial+=1
        if not d.tile_offsets.is_empty(): building+=1
        var surface:=cast(actual,13.)
        check(actual.distance_to(d.start_points[index])<1. and surface and surface.collider.get_meta("surface","")=="asphalt","Rapid jump %d on pavement"%(index+1))
    check(busy>0,"Interrupted active loading %d times"%busy)
    print("Interruptions with partial road blocks ",partial," partial building tiles ",building)
    var ticks:=0
    while ticks<1800 and (d.roads.loading or not d.pending.is_empty() or not d.roads.pending.is_empty()):
        await physics_frame
        ticks+=1
    await wait_ticks(50)
    var settled:=Vector2(game.car.position.x,game.car.position.z)
    var nearby_unbuilt:=0
    for key in d.unbuilt:
        if d.tile_center(key).distance_to(settled)<750: nearby_unbuilt+=1
    var skipped:=0
    for road in d.data.roads:
        if d.roads.loaded.has(road.id): continue
        for point in road.points:
            if Vector2(point[0],point[1]).distance_to(settled)<750:
                skipped+=1
                break
    print("Settlement frames ",ticks," unbuilt within 750 m ",nearby_unbuilt," missing roads ",skipped)
    check(ticks<1800 and nearby_unbuilt==0 and skipped==0,"Destination queue drains")
    audit_landmarks()
    audit_bridge()
    var seen:={}
    var duplicates:=[]
    for label in d.find_children("*","Label3D",true,false):
        if label.text.length()<4 or label.position.distance_to(game.car.position)>800: continue
        var key=label.text+str(label.position)
        if seen.has(key): duplicates.append(key)
        seen[key]=true
    print("Duplicate labels ",duplicates.slice(0,5))
    check(duplicates.is_empty(),"No repeated city signs after interruption")

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    await wait_ticks(40)
    await tap(KEY_M)
    if "--stress" in OS.get_cmdline_user_args(): await interrupt_streaming()
    for key in [KEY_8,KEY_7,KEY_9,KEY_6,KEY_8,KEY_1]:
        await place_fixture(key-KEY_1)
        await wait_ticks(24)
        var name=game.location.text.to_upper()
        print(key," ",game.car.position," ",name)
        var expected="HIGGINS" if key in [KEY_7,KEY_8] else ("93" if key==KEY_6 else ("BROOKS" if key==KEY_1 else "BROADWAY"))
        check(expected in name and game.car.surface=="asphalt","Located on pavement after jump")
        if key==KEY_8: audit_bridge()
        if key==KEY_9: audit_landmarks()
    print("Downtown failures ",failures)
    quit(int(failures>0))
