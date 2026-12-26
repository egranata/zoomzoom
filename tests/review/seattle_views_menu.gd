extends SceneTree

# Independent spatial controls from OSM ways 12903132 and 1582075567.
const TARGETS = {
    "Needle":["SpaceNeedle",Vector2(-1000,278),184., "5th Avenue North"],
    "Wheel":["GreatWheel",Vector2(-494,1873),53., "Alaskan Way"]
}
var game
var failures:=0
var args:=OS.get_cmdline_user_args()

func _initialize(): run.call_deferred()

func check(ok:bool,msg:String):
    if not ok:
        print("FAIL ",msg)
        failures+=1

func press(key:Key):
    for state in [true,false]:
        var ev:=InputEventKey.new()
        ev.physical_keycode=key
        ev.pressed=state
        Input.parse_input_event(ev)
        Input.flush_buffered_events()

func button(id:String):
    var found=game.menu.find_children(id,"Button",true,false)
    check(found.size()==1,"button "+id)
    if found.size()!=1: return null
    return found[0]

func click(b):
    var bounds:Rect2=b.get_global_rect()
    check(root.get_visible_rect().encloses(bounds),"clipped "+b.name)
    for label in b.find_children("*","Label",true,false):
        check(bounds.grow(1).encloses(label.get_global_rect()),"label overflow "+label.text)
    var p:=bounds.get_center()+Vector2(bounds.size.x*.42,0)
    var move:=InputEventMouseMotion.new()
    move.position=p
    root.push_input(move,true)
    for state in [true,false]:
        var mouse:=InputEventMouseButton.new()
        mouse.position=p
        mouse.button_index=MOUSE_BUTTON_LEFT
        mouse.pressed=state
        root.push_input(mouse,true)

func landmarks(d,id:String):
    var groups=d.find_children("SeattleIcons","Node3D",true,false)
    check(groups.size()==1,"single Seattle icon group")
    if groups.size()!=1: return
    if id=="Needle" and "--picture" in args:
        var piers:=[]
        var rail_count:=0
        for child in groups[0].get_children():
            if not child is MultiMeshInstance3D: continue
            var multi:MultiMesh=child.multimesh
            for i in multi.instance_count:
                var t:Transform3D=child.global_transform*multi.get_instance_transform(i)
                if absf(t.basis.z.length()-2.02)<.01 and t.basis.y.length()<.02:
                    rail_count+=1
                if absf(t.basis.y.length()-7.6)<.01 and t.basis.y.normalized().y>.95:
                    piers.append([t.origin.x,t.origin.z])
        print("Streetcar rail pieces ",rail_count," parking meshes ",d.parking.cars.size())
        check(rail_count>1000 and d.parking.cars.size()==6,"street details")
        for car_mesh in d.parking.cars:
            check(car_mesh.surface_get_array_len(0)>900,"detailed parked car mesh")
        var file:=FileAccess.open(OS.get_environment("XDG_DATA_HOME")+"/piers.json",FileAccess.WRITE)
        file.store_string(JSON.stringify(piers))
        file.close()
    var nodes=groups[0].find_children(TARGETS[id][0],"Node3D",true,false)
    check(nodes.size()==1,"single "+id)
    if nodes.size()!=1: return
    var boxes: Array[AABB]=[]
    for g in nodes[0].find_children("*","GeometryInstance3D",true,false):
        if g.is_visible_in_tree(): boxes.append(g.global_transform*g.get_aabb())
    if nodes[0] is GeometryInstance3D: boxes.append(nodes[0].global_transform*nodes[0].get_aabb())
    check(not boxes.is_empty(),"missing geometry "+id)
    if boxes.is_empty(): return
    var area:=boxes[0]
    for b in boxes: area=area.merge(b)
    var center:Vector3=nodes[0].global_position
    print(id," bounds ",area," renderers ",boxes.size())
    check(Vector2(center.x,center.z).distance_to(TARGETS[id][1])<25,"landmark position")
    # Godot's dummy renderer supplies zero extents for MultiMesh.
    if DisplayServer.get_name()!="headless":
        check(absf(area.size.y-TARGETS[id][2])<12,"landmark height")
    check(boxes.size()>=2,"incomplete landmark")
    var cam:Camera3D=game.camera
    var aim:=center+Vector3.UP*float(TARGETS[id][2])*.80
    var screen:=cam.unproject_position(aim)
    print("upper center projects to ",screen," viewport ",root.get_visible_rect())
    check(not cam.is_position_behind(aim) and root.get_visible_rect().has_point(screen),"landmark outside view at launch")
    var probe:=PhysicsRayQueryParameters3D.create(cam.global_position,aim)
    probe.exclude=[game.car.get_rid()]
    var hit:=root.world_3d.direct_space_state.intersect_ray(probe)
    if hit: print("Sightline to ",id," hit ",hit.collider.name," at ",hit.position)
    check(not hit or hit.position.distance_to(aim)<30,"blocked landmark sightline")

func gondolas(d):
    var wheel=d.find_children("GreatWheel","Node3D",true,false)[0]
    var glass=wheel.find_children("Glazing","MultiMeshInstance3D",true,false).filter(func(m): return m.multimesh.instance_count==42)
    check(glass.size()==1,"gondola glazing")
    if glass.size()!=1: return
    var mesh:MultiMesh=glass[0].multimesh
    check(mesh.instance_count==42,"gondola count")
    if DisplayServer.get_name()=="headless": return
    var first:=mesh.get_instance_transform(0)
    for i in 20:
        if "--picture" in args and paused: press(KEY_UP)
        await process_frame
    var end:=mesh.get_instance_transform(0)
    check(end.origin.distance_to(first.origin)>.05,"wheel motion")
    for i in mesh.instance_count:
        var pose:=mesh.get_instance_transform(i)
        check(pose.basis.y.normalized().dot(Vector3.UP)>.999,"level gondola")
    var mount:Node3D=glass[0].get_parent()
    var low:=INF
    for part in mount.get_children():
        if not part is MultiMeshInstance3D: continue
        var model:MultiMesh=part.multimesh
        for i in model.instance_count:
            var bounds: AABB=(part.global_transform*model.get_instance_transform(i))*model.mesh.get_aabb()
            low=minf(low,bounds.position.y)
    var p:Vector3=wheel.global_position
    var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*4,p-Vector3.UP)
    var deck:=root.world_3d.direct_space_state.intersect_ray(q)
    check(not deck.is_empty() and low>deck.position.y,"cabin below pier")
    if deck: print("Cabin clearance ",low-deck.position.y)
    print("Gondolas ",mesh.instance_count," motion ",end.origin.distance_to(first.origin))

func choose(id:String):
    click(button("Seattle"))
    var stale=button(id)
    if not stale: return
    click(button("Track"))
    stale.pressed.emit()
    check(not game.running and game.menu!=null,"stale start after changing region")
    click(button("Elko"))
    click(button("Seattle"))
    click(button(id))
    for i in 10: await process_frame
    if not game.running or not game.district or not game.district.seattle:
        check(false,"Seattle launch "+id)
        return
    var d=game.district
    var car=game.car
    if "--missing" in args:
        check(paused and game.blocked_spawn and not d.stream.attempts,"empty cache")
        press(KEY_UP)
        await process_frame
        check(paused and not d.stream.attempts,"offline retry")
    else:
        # The desktop may have sent FOCUS_OUT while the scene loaded.
        if "--picture" in args and paused and not game.blocked_spawn: press(KEY_UP)
        for i in 30:
            if "--picture" in args and paused: press(KEY_UP)
            await physics_frame
        var p:=Vector2(car.position.x,car.position.z)
        var axis:=Vector2(-car.basis.z.x,-car.basis.z.z)
        check(car.surface=="asphalt" and not paused and axis.y>.45,"southbound on pavement")
        press(KEY_M)
        await physics_frame
        var map=game.street_map
        var label=map.road_label(p,axis)
        print(id," at ",p," heading ",axis," on ",label)
        check(map.visible and map.inside(p) and label==TARGETS[id][3],"map and heading")
        landmarks(d,id)
        if id=="Wheel": await gondolas(d)
        if "--picture" in args:
            await RenderingServer.frame_post_draw
            root.get_texture().get_image().save_png(OS.get_environment("XDG_DATA_HOME")+"/"+id+".png")
        if "--picture" in args and paused: press(KEY_UP)
        var off:=0
        for i in 280:
            if "--picture" in args and paused: press(KEY_UP)
            game.pressed="W"
            await physics_frame
            if car.surface!="asphalt": off+=1
        check(not paused and not off and map.trip_metres>30,"first 30 m")
        print("Trip ",map.trip_metres," off pavement ",off," stats ",d.stream.stats)
        if "--offline-cache" in args:
            check(d.stream.stats.hits>0 and not d.stream.stats.bytes,"offline replay")
        press(KEY_ESCAPE)
    press(KEY_ESCAPE)
    for i in 4: await process_frame
    check(game.menu!=null and not paused,"second launch ready")

func run():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 3: await process_frame
    for id in ["Wheel","Needle"]:
        await choose(id)
    print("Menu failures ",failures)
    quit(int(failures>0))
