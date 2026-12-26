extends SceneTree
# Stress real tiles independently of the uninterrupted driving fixtures.
const LANDMARKS := {
    Vector2i(-4,1): ["MISSOULA", "CITY LIMIT"],
    Vector2i(-1,-1): ["THE FAIRBRIDGE INN & SUITES", "AUTOZONE"],
    Vector2i(0,-1): ["CITY BREW"],
    Vector2i(0,0): ["LUCKY DIAMOND CASINO"],
    Vector2i(13,-15): ["THE WILMA", "FLORENCE", "FIRST INTERSTATE BANK"],
    Vector2i(13,-17): ["MISSOULA COUNTY COURTHOUSE"],
    Vector2i(14,-18): ["NORTHERN PACIFIC RAILROAD DEPOT", "CrossingsCollision"],
    Vector2i(11,-19): ["BuildingsTooleCrossingCollision"],
    Vector2i(-14,35): ["KT'S HAYLOFT SALOON"],
    Vector2i(-13,35): ["MAGIC DIAMOND CASINO", "TOWN PUMP"],
    Vector2i(-13,36): ["TRACTOR SUPPLY COMPANY"],
}
var district
var baseline := {}
var failures := 0
var overlap := 0
var samples := 0

func _initialize(): begin.call_deferred()

func check(ok:bool, message:String):
    if not ok:
        failures+=1
        print("FAIL ", message)

func jump(p:Vector2):
    district.focus(p,true)
    district.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
    await physics_frame
    await physics_frame
    var refs := {}
    for pack in district.stream.active.values():
        for r in pack.roads:
            refs[r.id]=refs.get(r.id,0)+1
            overlap=maxi(overlap,refs[r.id])
    check(district.available(p),"unavailable at "+str(p))
    check(district.roads.road_refs==refs,"stale road references at "+str(p))
    check(district.roads.by_id.size()==district.data.roads.size()+refs.size(),"missing or duplicate ways at "+str(p))

func visit(k:Vector2i):
    await jump(district.tile_center(k))
    var tile=district.resident[k]
    var labels:=[]
    var meshes:=[]
    for sign in tile.find_children("*","Label3D",true,false): labels.append(sign.text)
    for body in tile.find_children("*","StaticBody3D",true,false): labels.append(str(body.name))
    for item in tile.find_children("*","MeshInstance3D",true,false):
        for i in item.mesh.get_surface_count():
            meshes.append(hash(item.mesh.surface_get_arrays(i)))
    var custom:=["MISSOULA","CITY LIMIT","THE WILMA","FLORENCE","CrossingsCollision","BuildingsTooleCrossingCollision"]
    for name in LANDMARKS[k]:
        var expected:=0 if "--no-enhancements" in OS.get_cmdline_user_args() and name in custom else 1
        check(labels.count(name)==expected,"%s unexpected count in %s, saw %s"%[name,k,labels])
    check(not meshes.is_empty(),"empty tile "+str(k))
    if baseline.has(k):
        check(meshes==baseline[k],"mesh changed in rebuilt tile "+str(k))
    else:
        print("Tile ",k," geometry ",hash(meshes))
    baseline[k]=meshes

# Frozen endpoints from the two source fragments, covering the shared node
# and the availability cut in every travel lane on either side of the road.
func seam(a:Vector2,b:Vector2,c:Vector2,lanes:Array):
    await jump(b)
    var world=root.world_3d.direct_space_state
    var bad:=[]
    var gap:=0.
    for offset in lanes:
        var last:=INF
        for i in range(-60,641):
            var axis:=a.direction_to(b) if i<0 else b.direction_to(c)
            var p:=b+axis*(i*.25)+axis.orthogonal()*float(offset)
            var y:float=district.elevation(p.x,p.y)
            var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,y+1.5,p.y),Vector3(p.x,y-1.5,p.y))
            var hit=world.intersect_ray(ray)
            samples+=1
            if not district.available(p) or not hit or hit.collider.get_meta("surface","")!="asphalt":
                if bad.size()<4: bad.append([p,hit.get("position"),hit.get("collider")])
                continue
            if is_finite(last): gap=maxf(gap,absf(hit.position.y-last))
            last=hit.position.y
    check(not bad and gap<.10,"at %s bad pavement %s, max step %.4f m"%[b,bad,gap])

func begin():
    district=load("res://missoula.gd").new()
    root.add_child(district)
    if "--no-enhancements" in OS.get_cmdline_user_args():
        for k in LANDMARKS: await visit(k)
        print("Opt-out failures ",failures)
        quit(int(failures>0))
        return
    for cycle in 3:
        for k in LANDMARKS: await visit(k)
        # Interrupt a dense tile whose final batch adds the bespoke station.
        var key:=Vector2i(14,-18)
        district.build_chunk(key)
        check(district.tile_offsets.has(key),"fixture did not suspend")
        var old=weakref(district.resident[key])
        await jump(Vector2(-8913.127,65038.995))
        check(not old.get_ref() and not district.tile_offsets.has(key),"suspended tile survived eviction")
        await seam(Vector2(-3088.182,11483.574),Vector2(-3007.95,12115.618),Vector2(-2939.444,12678.904),[-5.25,-1.75,1.75,5.25])
        await jump(Vector2(-8492.956,-95209.444))
        await seam(Vector2(-4587.332,-11285.529),Vector2(-4632.265,-11295.634),Vector2(-4790.325,-11327.984),[-1.75,1.75])
        await seam(Vector2(-4657.516,-11268.598),Vector2(-4713.702,-11277.269),Vector2(-4815.073,-11289.931),[-1.75,1.75])
        await visit(key)
        print("Cycle ",cycle+1," nodes ",get_node_count()," memory ",OS.get_static_memory_usage()," stream ",district.stream.stats)
    check(overlap>1,"fixture did not exercise overlapping band ownership")
    var stream=district.stream
    var requests:=0
    if stream.origin_port and not stream.offline: requests=stream.stats.mounts-stream.stats.hits
    check(stream.attempts==requests and stream.stats.failed==0,"unexpected connection or failed mount")
    print("Requests ",stream.attempts)
    print("Rays ",samples," maximum ownership ",overlap," failures ",failures)
    quit(int(failures>0))
