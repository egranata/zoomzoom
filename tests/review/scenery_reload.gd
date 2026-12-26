extends SceneTree

var district
var failures:=0

func _initialize():
    begin.call_deferred()

func check(ok:bool, message:String):
    if not ok:
        print("FAIL ",message)
        failures+=1

func wait_ticks(frames:int):
    for i in frames: await physics_frame

func pavement(p:Vector2):
    var y:float=district.elevation(p.x,p.y)
    var result=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
        Vector3(p.x,y+13,p.y),Vector3(p.x,y-2,p.y)))
    if not result or result.collider.get_meta("surface","")!="asphalt": return null
    return result.collider

func count_signs() -> Dictionary:
    var signs:={}
    for item in district.find_children("*","Label3D",true,false):
        if item.text.length()<4 or Vector2(item.global_position.x,item.global_position.z).distance_to(district.last_focus)>300: continue
        var id=item.text+str(item.global_position)
        signs[id]=signs.get(id,0)+1
    return signs

func ids() -> Array:
    var result:=[]
    for tile in district.resident.values():
        result.append(tile.get_instance_id())
    return result

func visit(p:Vector2):
    district.focus(p,true)
    await wait_ticks(4)
    var road=pavement(p)
    check(road!=null,"Landing off pavement "+str(p))
    return road

func begin():
    district=load("res://missoula.gd").new()
    root.add_child(district)
    district.roads.set_process(false)
    var brooks:=Vector2.ZERO
    var downtown:=Vector2(3403.88,-3785.33)
    var lolo:=Vector2(-3256.73,10098.88)
    var previous:=[]
    var old_p:=Vector2.INF
    var initial:={}
    var lights:={}
    var peak:=0
    for pass_number in 3:
        for point in [brooks,downtown,lolo]:
            var road=await visit(point)
            var road_count:int=district.roads.active_cells.size()
            var buildings:int=district.resident.size()
            print("Visit ",point," building / road tiles ",buildings," / ",road_count)
            check(buildings>0 and road_count>0,"Empty active set")
            peak=maxi(peak,buildings)
            for id in previous: check(not is_instance_id_valid(id),"Old node still alive "+str(id))
            if old_p.is_finite():
                check(pavement(old_p)==null,"Stale asphalt "+str(old_p))
            old_p=point
            previous=ids()
            if road: previous.append(road.get_instance_id())
            var signs:=count_signs()
            if pass_number==0:
                initial[point]=signs
                lights[point]=district.roads.find_children("*","OmniLight3D",true,false).size()
            else:
                check(initial[point]==signs,"Reloaded signs differ at "+str(point))
                check(lights[point]==district.roads.find_children("*","OmniLight3D",true,false).size(),"Repeated street lights")
            check(signs.size()>0,"No local labels "+str(point))
    check(district.roads.evictions>0,"No road evictions")
    # Move less than normal retention radius, then ask the same scene to trim.
    await visit(brooks)
    var old:=ids()
    var near:=Vector2(0,-900)
    district.focus(near,true)
    await wait_ticks(3)
    var before:=district.resident.size() as int
    var road_before:=district.roads.active_cells.size() as int
    district.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
    check(district.pressure_until>Time.get_ticks_msec(),"Memory warning starts pressure window")
    district.trim_memory()
    await wait_ticks(3)
    print("Pressure ",before," -> ",district.resident.size()," road ",road_before," -> ",district.roads.active_cells.size())
    check(before>district.resident.size() and road_before>district.roads.active_cells.size(),"Pressure failed to reclaim retained cells")
    check(old.any(func(id):return not is_instance_id_valid(id)),"No old nodes freed")
    for key in district.resident: check(district.tile_center(key).distance_to(near)<=751,"Far tile retained "+str(key))
    await visit(brooks)
    check(initial[brooks]==count_signs(),"Brooks signage after trimming")
    print("Peak tiles ",peak," road evictions ",district.roads.evictions," failures ",failures)
    quit(int(failures!=0))
