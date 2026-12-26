extends SceneTree

const WYE := Vector2(-7005,-12766)
var failures:=0

func _initialize(): run.call_deferred()

func check_joints(d):
    var roads=d.roads
    var pairs:=0
    var rays:=0
    var worst:=0.
    var step:=0.
    var world=root.world_3d.direct_space_state
    for links in roads.ends.values():
        if links.size()<2: continue
        var ways:=[]
        for link in links:
            var r=roads.by_id[link.id]
            if r.tags.highway.begins_with("motorway") or r.tags.highway.begins_with("trunk") or r.tags.highway.begins_with("primary"):
                ways.append(r)
        if ways.size()<2: continue
        for i in ways.size():
            var a=ways[i]
            for j in range(i):
                var b=ways[j]
                for ai in [0,-1]:
                    for bi in [0,-1]:
                        if a.nodes[ai]!=b.nodes[bi]: continue
                        var p:=Vector2(a.points[ai][0],a.points[ai][1])
                        if p.distance_to(WYE)>260: continue
                        pairs+=1
                        var h:float=roads.deck_height(p,a.id)
                        var delta:=absf(h-roads.deck_height(p,b.id))
                        worst=maxf(worst,delta)
                        if delta>.02:
                            print("Height disagreement ",a.id," ",b.id," ",p," ",delta)
                            failures+=1
                        var last:=INF
                        for k in range(-12,13):
                            var r=a if k<0 else b
                            var idx:int=ai if k<0 else bi
                            var other=r.points[1 if idx==0 else -2]
                            var at:=p+p.direction_to(Vector2(other[0],other[1]))*(.125*absi(k))
                            var y:float=roads.deck_height(at,r.id)
                            var pos:=Vector3(at.x,y,at.y)
                            var ray:=PhysicsRayQueryParameters3D.create(pos+Vector3.UP*1.5,pos-Vector3.UP*1.5)
                            var hit=world.intersect_ray(ray)
                            rays+=1
                            if not hit or hit.collider.get_meta("surface","")!="asphalt":
                                print("Absent asphalt ",r.id," ",pos)
                                failures+=1
                                break
                            if is_finite(last):
                                var change:=absf(last-hit.position.y)
                                step=maxf(change,step)
                                if change>.12:
                                    print("Collision step ",a.id," ",b.id," ",at," ",change)
                                    failures+=1
                            last=hit.position.y
    if pairs!=37 or rays!=925: failures+=1
    print("Wye pairs ",pairs," max endpoint difference ",worst," rays ",rays," max vertical step ",step," failures ",failures)

# The loop of 5768538 returns below both trunk decks. Sample both
# colliders separately at each source crossing and at both wheel tracks.
func check_underpass(d):
    var world=root.world_3d.direct_space_state
    for id in ["96209520","41855912"]:
        var r=d.roads.by_id[id]
        var a:=Vector2(r.points[0][0],r.points[0][1])
        var b:=Vector2(r.points[-1][0],r.points[-1][1])
        var u:=Vector2(-7040.435,-12763.314) if id=="96209520" else Vector2(-7004.694,-12734.399)
        var v:=Vector2(-7004.694,-12734.399) if id=="96209520" else Vector2(-6983.906,-12716.323)
        var p:Vector2=Geometry2D.segment_intersects_segment(a,b,u,v)
        var gap:=INF
        for j in [-1,0,1]:
            var q:=p+u.direction_to(v).orthogonal()*float(j)
            var ground:float=d.elevation(q.x,q.y)
            var base:=Vector3(q.x,ground,q.y)
            var high=world.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*15,base+Vector3.UP*3))
            var low=world.intersect_ray(PhysicsRayQueryParameters3D.create(base+Vector3.UP*2,base-Vector3.UP))
            if not high or not low or high.collider.get_meta("surface","")!="asphalt" or low.collider.get_meta("surface","")!="asphalt":
                print("Missing separate road surfaces ",id," ",q)
                failures+=1
                continue
            gap=minf(gap,high.position.y-low.position.y)
            if absf(d.roads.deck_height(q,"5768538")-ground)>.02: failures+=1
        print("Underpass ",id," minimum pavement separation ",gap)
        if gap<4.5: failures+=1

# Verify locality against every original valley sample and measure the
# change of grade at the former fold in both lanes of each carriageway.
func check_cut(d):
    var terrain=d.terrain_grid
    var source=d.valley.corridor
    var original=load("res://terrain_grid.gd").new()
    original.bounds=terrain.bounds
    original.core=terrain.core
    var changed:=0
    var max_edit:=0.
    for row in terrain.city.size():
        var values=source.heights[source.z0+row]
        original.city.append(values.slice(source.x0,source.x0+terrain.city[row].size()))
        for col in terrain.city[row].size():
            var diff:=absf(terrain.city[row][col]-original.city[row][col])
            if diff==0: continue
            var at:=Vector2(terrain.core.position)+Vector2(col,row)*40
            if at.distance_to(Vector2(-6000,-11920))>=240: failures+=1
            changed+=1
            max_edit=maxf(max_edit,diff)
    print("Valley edits ",changed," largest ",max_edit)
    if changed==0: failures+=1
    d.focus(Vector2(-6000,-11920),true)
    await physics_frame
    await physics_frame
    var world=root.world_3d.direct_space_state
    for segment in [[Vector2(-5715.755,-11707.577),Vector2(-6180.27,-12093.062)],
                    [Vector2(-6186.045,-12068.738),Vector2(-5670.028,-11641.254)]]:
        var axis:Vector2=segment[0].direction_to(segment[1])
        for lane in [-1.75,1.75]:
            var start:Vector2=segment[0]+axis.orthogonal()*lane
            var center:=start+axis*((-6000.-start.x)/axis.x)
            var grades:=[]
            for grid in [original,terrain]:
                var before:=center-axis*2
                var after:=center+axis*2
                var bend:=absf(grid.at(before.x,before.y)+grid.at(after.x,after.y)-2*grid.at(center.x,center.y))/2
                grades.append(bend)
            print("Grade change ",center," ",grades)
            if grades[1]>=grades[0]: failures+=1
            var last:=INF
            for j in range(-500,501):
                var at:=center+axis*(j*.5)
                var p:=Vector3(at.x,terrain.at(at.x,at.y),at.y)
                var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*12,p-Vector3.UP*2)
                var hit=world.intersect_ray(ray)
                if not hit or hit.collider.get_meta("surface","")!="asphalt" or (is_finite(last) and absf(hit.position.y-last)>.12):
                    print("Bad cut collision ",at)
                    failures+=1
                    break
                last=hit.position.y

func run():
    var d=load("res://missoula.gd").new()
    root.add_child(d)
    for p in [WYE,Vector2(-8913,65039),WYE]:
        d.focus(p,true)
        await physics_frame
        await physics_frame
        if p==WYE:
            check_joints(d)
            check_underpass(d)
    await check_cut(d)
    print("Total failures ",failures)
    quit(int(failures>0))
