extends SceneTree
var d
var failures:=0
var pose:Transform3D

func _initialize():
    begin.call_deferred()

func check(value:bool,title:String):
    print("OK " if value else "FAIL ",title)
    failures+=int(not value)

func ray(a:Vector3,b:Vector3):
    return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b))

func visit(index:int):
    pose=d.spawn(index)
    await physics_frame
    await physics_frame

func crosses():
    var bodies=d.find_children("CrossingsCollision","StaticBody3D",true,false)
    check(bodies.size()==1,"Single sculpture collision group")
    if bodies.size()!=1:return
    var body=bodies[0]
    var predicted:=Vector2(3613.4,-4271.8)
    check(Vector2(body.global_position.x,body.global_position.z).distance_to(predicted)<.2,"Crossings OSM center")
    var pairs:={}
    var visible:=0
    for part in body.get_children():
        if part is CollisionShape3D and part.shape is BoxShape3D and part.shape.size.y>3 and absf(part.basis.y.x)>.1:
            var k:=roundi(part.position.x*100)
            if not pairs.has(k): pairs[k]=[]
            pairs[k].append(signf(part.basis.y.x))
            var eye:=pose.origin+Vector3.UP*2.6
            var result=ray(eye,part.global_position)
            if result and result.collider==body and absf(body.shape_owner_get_owner(body.shape_find_owner(result.shape)).basis.y.x)>.1: visible+=1
    check(pairs.size()==4 and pairs.values().all(func(pair):return pair.has(-1.) and pair.has(1.)),"Four paired, crossing beam axes")
    check(visible>=4,"Approach sightlines to beams %d of 8"%visible)
    var painted=body.get_parent().get_node_or_null("Enamel")
    check(painted and painted.multimesh.instance_count==8,"Eight painted beams")
    return body.get_instance_id()

func coffee():
    var bodies=d.find_children("BuildingsTooleCrossingCollision","StaticBody3D",true,false)
    check(bodies.size()==1,"Single Toole building")
    if bodies.size()!=1:return
    var body=bodies[0]
    var floor_y:float=d.elevation(2816.35,-4622.14)
    var poi:=Vector3(2816.35,floor_y,-4622.14)
    var result=ray(poi+Vector3.UP*22,poi)
    check(result and result.collider==body,"Roof directly above 812 Toole POI")
    var signs:=0
    var visible:=0
    var unit:=false
    for text in body.get_parent().find_children("*","Label3D",true,false):
        var words:String=text.text.replace(" ","").replace("\n","")
        if words=="812D": unit=true
        if words!="HUNTERBAY":continue
        var target:Vector3=text.global_position
        if target.distance_to(poi)>10:continue
        signs+=1
        for approach in [0.,15.,30.]:
            var eye:=pose.origin+Vector3.UP*2.65-pose.basis.z*float(approach)
            if text.global_basis.z.dot(eye-target)<0:continue
            if ray(eye,target).is_empty():
                visible+=1
                break
    check(signs>=2 and visible>0,"Street-facing Hunter Bay signs %d, sightlines %d"%[signs,visible])
    check(unit,"Business-published unit D")
    return body.get_instance_id()

func begin():
    d=load("res://missoula.gd").new()
    root.add_child(d)
    for attempt in 2:
        await visit(10)
        var x=crosses()
        await visit(11)
        var c=coffee()
        await visit(5)
        if x and c: check(not is_instance_id_valid(x) and not is_instance_id_valid(c),"Landmarks leave memory at Lolo")
    print("Landmark failures ",failures)
    quit(int(failures>0))
