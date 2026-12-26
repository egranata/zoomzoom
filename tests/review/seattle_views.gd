extends SceneTree

# Probe the actual Jolt surface. Don't use the road's deck-height function
# to decide which surface to test, since wrong-way overhangs are a risk.
const STATIONS = [
    Vector2(-869,-100), Vector2(-860,355), Vector2(-533,773),
    Vector2(-124,1132), Vector2(147,1557), Vector2(312,1828),
    Vector2(518,2158), Vector2(627,2474),
]
var game
var district
var car
var failures:=0
var checked:={}
var observations:=0
var worst:=0.
var missing:=0
var blocked:=0
var bad_steps:=0

func _initialize():
    run.call_deferred()

func check(ok:bool, msg:String):
    if not ok:
        print("FAIL ",msg)
        failures+=1

func ray(p:Vector2, high:float, low:float):
    var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,high,p.y),Vector3(p.x,low,p.y))
    q.exclude=[car.get_rid()]
    return root.world_3d.direct_space_state.intersect_ray(q)

func sample(road, junction:=Vector2.INF):
    var path:=Curve2D.new()
    for p in road.points: path.add_point(Vector2(p[0],p[1]))
    var length:=path.get_baked_length()
    var lanes:=int(road.lanes)
    for lane in lanes:
        var lateral:float=road.width*((lane+.5)/lanes-.5)
        var previous:=INF
        for i in ceili(length*2):
            var pose:=path.sample_baked_with_rotation(minf(length-.03,.24+i*.5))
            var p:=pose.origin+pose.y*lateral
            if junction.is_finite() and junction.distance_to(p)>12.: continue
            var y:float=district.elevation(p.x,p.y)
            var hit=ray(p,y+3.25,y-.3)
            observations+=1
            if not hit or hit.collider.get_meta("surface","")!="asphalt":
                if missing<8: print("Miss ",p," ",road.id," ",hit.collider.name if hit else "air")
                missing+=1
                continue
            var h:float=hit.position.y
            if is_finite(previous):
                var dy:=absf(h-previous)
                if dy>.125:
                    if bad_steps<8 or dy>worst: print("Step ",dy," at ",p," on ",road.id," lane ",lane," lift ",h-y)
                    bad_steps+=1
                worst=maxf(worst,dy)
            previous=h
            var obstruction=ray(p,h+2.3,h+.08)
            if obstruction:
                if blocked<8: print("Blocked ",p," ",road.id," ",obstruction.collider.name)
                blocked+=1

func bridges():
    district.driver=null
    district.focus(Vector2(622,2367),true)
    for i in 4: await physics_frame
    for pair in [["6516987","425820657"],["1314151137","26419250"]]:
        var road=district.roads.by_id[pair[0]]
        var p:=Vector2(road.points[-1][0],road.points[-1][1])
        var q:=Vector2(road.points[-2][0],road.points[-2][1])
        var axis:=q.direction_to(p)
        var gap:=absf(district.roads.deck_height(p,pair[0])-district.roads.deck_height(p,pair[1]))
        print(road.name," joint ",p," deck separation ",gap)
        check(gap<.01,"bridge endpoints diverge")
        for lane in [-1.75,1.75]:
            var t:Vector2=p+axis.orthogonal()*lane
            var y:float=district.elevation(t.x,t.y)
            var a=ray(t-axis*.16,y+7.,y)
            var b=ray(t+axis*.16,y+7.,y)
            var delta:=absf(a.position.y-b.position.y) if a and b else INF
            print("Lane ",lane," crossing gap ",delta)
            check(delta<.1,"approach step at "+str(t))

func survey():
    district.driver=null
    for station in STATIONS:
        district.focus(station,true)
        # Include colliders owned by nearby buildings as well as the roads.
        for i in 4: await physics_frame
        for road in district.roads.by_id.values():
            if checked.has(road.id) or road.name not in ["5th Avenue","5th Avenue North","5th Avenue South"]: continue
            var p:=Vector2(road.points[0][0],road.points[0][1])
            if station.distance_to(p)>265 or p.y< -300 or p.y>2610: continue
            checked[road.id]=true
            sample(road)
    check(checked.size()==74,"complete Fifth coverage")
    print("Fifth ",checked.size()," ways ",observations," samples, missing ",missing," blocked ",blocked," step failures ",bad_steps," worst ",worst)
    for id in ["1123270426","88999331","1025109925","293623336","465797042","617433069","1121501786","6508961","1121501787","1268987448","104662531","22927950"]:
        check(checked.has(id),"unvisited control "+id)
    district.focus(Vector2(300,1800),true)
    for i in 4: await physics_frame
    var streets={
        Vector2(216.272,1669.646):["1418183268","22927968"],
        Vector2(265.04,1749.309):["1023272364","240874276"],
        Vector2(314.20,1829.594):["191144466"],
        Vector2(362.54,1908.712):["1047861715","679639327"]
    }
    for junction in streets:
        for id in streets[junction]:
            sample(district.roads.by_id[id],junction)
    print("Including cross streets ",observations," samples, missing ",missing," blocked ",blocked," step failures ",bad_steps," worst ",worst)
    check(not missing and not blocked and not bad_steps, "pavement, headroom and grade")

# Drive from Seneca past Madison, following each lane with modest throttle
# on a fixed bearing. The controller has no knowledge of the road surface.
func exercise(lane:int):
    var start:=Vector2(216.272,1669.646)
    var axis:=start.direction_to(Vector2(362.54,1908.712))
    start+=axis*10.+axis.orthogonal()*3.5*lane
    var origin:=Vector3(start.x,district.elevation(start.x,start.y)+.55,start.y)
    check(game.local_stop(Transform3D(Basis(Vector3.UP,atan2(-axis.x,-axis.y)),origin)),"load Seneca")
    for i in 20: await physics_frame
    var peak:=0.
    var rough:=0
    var metres:=0.
    var slow:=0
    for i in 2400:
        var travel:=Vector2(car.position.x,car.position.z)-start
        metres=travel.dot(axis)
        var cross:=travel.dot(axis.orthogonal())
        peak=maxf(peak,absf(cross))
        if car.surface!="asphalt": rough+=1
        if metres>=202 or peak>2 or paused: break
        if i>200 and car.speed_mps<1: slow+=1
        if slow>60: break
        var heading:=Vector2(-car.basis.z.x,-car.basis.z.z)
        var turn:float=-heading.angle_to(axis)-cross*.08-car.steer
        game.pressed="W" if car.speed_mps<8 else ""
        if absf(turn)>.009: game.pressed+=("A" if turn>0 else "D")
        await physics_frame
    game.pressed=""
    print("Lane ",lane," reached ",car.position," metres ",metres," lateral error ",peak," rough ",rough)
    check(metres>=202 and peak<1.5 and not rough and not paused, "travel beyond Madison")

func tower_check():
    district.driver=null
    var count:=0
    var samples:=0
    var hits:=0
    var hits_by_tower:={}
    for station in [Vector2(0,-150),Vector2(-160,410),Vector2(202,547)]:
        district.focus(station,true)
        for t in 4: await physics_frame
        for key in district.resident:
            for building in district.catalog[key].buildings:
                if not building.get("tower") or checked.has(building.id): continue
                var polygon:=PackedVector2Array()
                var base:=-INF
                for pt in building.points:
                    polygon.append(Vector2(pt[0],pt[1]))
                    base=maxf(base,district.elevation(pt[0],pt[1]))
                var rect:=Rect2(polygon[0],Vector2.ZERO)
                for p in polygon: rect=rect.expand(p)
                if station.distance_to(rect.get_center())>300: continue
                var idx:=Geometry2D.triangulate_polygon(polygon)
                var p:Vector2=(polygon[idx[0]]+polygon[idx[1]]+polygon[idx[2]])/3.
                var y:float=base+building.height
                var roof=ray(p,y+.25,y-.25)
                check(roof and roof.collider.name.begins_with("Buildings"),"missing tower roof "+building.id)
                checked[building.id]=true
                count+=1
                for r in district.roads.by_id.values():
                    if not r.name or r.tags.highway in ["service","motorway","motorway_link"]: continue
                    var path:=Curve2D.new()
                    for point in r.points:
                        path.add_point(Vector2(point[0],point[1]))
                    if path.get_closest_point(rect.get_center()).distance_to(rect.get_center())>rect.size.length()*.5+38.: continue
                    for lane in int(r.lanes):
                        var lateral:float=r.width*((lane+.5)/r.lanes-.5)
                        for i in floori(path.get_baked_length()):
                            var frame:=path.sample_baked_with_rotation(i+.3)
                            var at:=frame.origin+frame.y*lateral
                            if not rect.grow(28.).has_point(at): continue
                            var h:float=district.elevation(at.x,at.y)
                            var start:=Vector3(at.x,h+1.,at.y)
                            var end:=start+Vector3(frame.x.x,0,frame.x.y)*1.1
                            var q:=PhysicsRayQueryParameters3D.create(start,end)
                            q.exclude=[car.get_rid()]
                            var hit:=root.world_3d.direct_space_state.intersect_ray(q)
                            if hit and hit.collider.name.begins_with("Buildings"):
                                if hits<4: print("Wall ",building.id," ",r.name," ",at)
                                hits+=1
                            hits_by_tower[building.id]=true
                            samples+=1
    print("Towers ",count," with street samples ",hits_by_tower.size()," probes ",samples," building hits ",hits)
    check(count==18 and not hits and hits_by_tower.size()==18,"tower coverage and lane clearance")

func run():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 10: await physics_frame
    district=game.district
    car=game.car
    if not car or not district or not district.roads:
        print("FAIL Seattle scene unavailable")
        quit(1)
        return
    if "--towers" in OS.get_cmdline_user_args():
        await tower_check()
    elif "--drive" in OS.get_cmdline_user_args():
        for lane in [1,-1,0]:
            await exercise(lane)
    else:
        await bridges()
        if "--bridges" not in OS.get_cmdline_user_args(): await survey()
    print("Failures ",failures)
    quit(int(failures>0))
