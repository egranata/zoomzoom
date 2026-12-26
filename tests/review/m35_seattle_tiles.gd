extends SceneTree

var district
var failures:=0
var hashes:={}
const MIXED=Vector2i(-3,0)
const ARMORY=Vector2i(-1,-3)
const BOATS=Vector2i(0,-2)

func check(ok:bool,msg:String):
    if not ok:
        failures+=1
        print("FAIL ",msg)

func _initialize(): run.call_deferred()

func focus(p:Vector2):
    district.focus(p,true)
    await physics_frame
    await physics_frame
    var ids:={}
    var tiles:={}
    for pack in district.stream.active.values():
        for road in pack.roads: ids[road.id]=ids.get(road.id,0)+1
        for tile in pack.tiles:
            var key=Vector2i(tile.x,tile.z)
            check(not tiles.has(key),"duplicate tile "+str(key))
            tiles[key]=true
    check(ids==district.roads.road_refs and ids.size()==district.roads.by_id.size(),"stale roads")
    check(tiles.size()==district.catalog.size(),"stale catalog")
    for key in district.resident:
        check(tiles.has(key),"stale resident "+str(key))

func mesh_check(key:Vector2i,expected:Array):
    await focus(district.tile_center(key))
    var owner=district.resident[key]
    var ids=district.catalog[key].buildings.map(func(b):return b.id)
    for id in expected: check(ids.count(id)==1,"missing or duplicate "+id)
    var labels=owner.find_children("*","Label3D",true,false).map(func(label):return label.text)
    var enhanced:bool="--no-enhancements" not in OS.get_cmdline_user_args()
    if key==MIXED:
        check(labels.count("CIVIC HOTEL")==1 and labels.count("333 DEXTER")==1,"mixed tile labels")
    else:
        if key==ARMORY:
            check(labels.count("MOHAI")==(2 if enhanced else 0),"armory signs")
        var p:=Vector2(-46.4,-509.94) if key==ARMORY else Vector2(7.47,-466.55)
        var hit=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,100,p.y),Vector3(p.x,-10,p.y)))
        check(hit and hit.collider.get_parent()==owner,"model owner collision "+str(key))
        var label:="NAVAL RESERVE ARMORY BUILDING" if key==ARMORY else "CENTER FOR WOODEN BOATS"
        check(labels.count(label)==int(not enhanced),"baseline labels "+str(key))
    var geometry:=[]
    for m in owner.find_children("*","MeshInstance3D",true,false):
        if m.name.begins_with("Buildings") or m.name.begins_with("Windows"):
            geometry.append(hash(m.mesh.surface_get_arrays(0)))
    var digest:=hash(geometry)
    if hashes.has(key): check(hashes[key]==digest,"changed geometry "+str(key))
    else: print("Tile ",key," hash ",digest," labels ",owner.find_children("*","Label3D",true,false).map(func(label):return label.text))
    hashes[key]=digest
    check(not geometry.is_empty() and not owner.find_children("Buildings*","StaticBody3D",true,false).is_empty(),"no collision "+str(key))

func joints():
    await focus(Vector2(550,503))
    var roads=district.roads
    for pair in [["169473534","1393686431"],["1393686431","339831624"]]:
        var xy=roads.by_id[pair[0]].points[-1]
        var p=Vector2(xy[0],xy[1])
        var delta=absf(roads.deck_height(p,pair[0])-roads.deck_height(p,pair[1]))
        print("Denny ",pair," level change ",delta)
        check(delta<.2,"Denny joint "+str(pair))
    for pair in [["1442763522","339831624"],["243738296","243738306"]]:
        if pair[0]=="243738296": await focus(Vector2(-594,20))
        var lower=roads.by_id[pair[0]].points.map(func(pt):return Vector2(pt[0],pt[1]))
        var upper=roads.by_id[pair[1]].points.map(func(pt):return Vector2(pt[0],pt[1]))
        var found:=false
        for i in range(1,lower.size()):
            for j in range(1,upper.size()):
                var p=Geometry2D.segment_intersects_segment(lower[i-1],lower[i],upper[j-1],upper[j])
                if p==null: continue
                found=true
                var y=roads.deck_height(p,pair[0])
                var rise=roads.deck_height(p,pair[1])-y
                print(pair," crossing ",p," rise ",rise)
                check(rise>4.1,"grade separation "+str(pair))
                for h in [y,y+rise]:
                    var hit=root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,h+1,p.y),Vector3(p.x,h-1,p.y)))
                    check(hit and hit.collider.get_meta("surface","")=="asphalt","missing deck "+str(pair))
        check(found,"bad fixture")

func run():
    district=load("res://missoula.gd").new(false,true)
    root.add_child(district)
    if "--no-enhancements" in OS.get_cmdline_user_args():
        await mesh_check(MIXED,["231663364","512681243"])
        await mesh_check(ARMORY,["25985380"])
        await mesh_check(BOATS,["49747361"])
        print("Seattle baseline failures ",failures)
        quit(int(failures>0))
        return
    await joints()
    for i in 3:
        await mesh_check(MIXED,["231663364","512681243"])
        await mesh_check(ARMORY,["25985380"])
        await mesh_check(BOATS,["49747361"])
        var old=weakref(district.resident[ARMORY])
        district.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
        await focus(Vector2(4985,3666))
        check(not old.get_ref() and not district.catalog.has(ARMORY),"retained SLU owner")
        print("Cycle ",i," nodes ",get_node_count()," stream ",district.stream.stats)
    print("Seattle tile failures ",failures)
    quit(int(failures>0))
