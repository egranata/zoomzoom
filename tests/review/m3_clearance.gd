extends "m3_surface.gd"
var widths:={}
var blockers:={}
var samples:=0

func audit(name:String,route:Dictionary):
    for road in d.data.roads:
        widths[road.id]=road.width
    var ext="mission" if name.begins_with("north") else "bitterroot"
    var data=extension(ext)
    for road in data.roads: widths[road.id]=road.width
    var box:=BoxShape3D.new()
    var q:=PhysicsShapeQueryParameters3D.new()
    q.shape=box
    var space=root.world_3d.direct_space_state
    var last:=Vector2.INF
    for i in route.ways.size():
        var key=route.ids[i]+"/"+route.ids[i+1]
        var id=owner[key]
        if "--critical-only" in OS.get_cmdline_user_args() and not id in ["5768538","41855916-mission-0","92495238"]: continue
        var a:=Vector2(route.points[i][0],route.points[i][1])
        var b:=Vector2(route.points[i+1][0],route.points[i+1][1])
        var axis=a.direction_to(b)
        var steps:=maxi(1,ceili(a.distance_to(b)/4.))
        box.size=Vector3(maxf(1.84,widths[id]-.45),1.2,a.distance_to(b)/steps+.06)
        var rot:=Basis(Vector3.UP,atan2(axis.x,axis.y))
        for j in steps:
            var mid:=a.lerp(b,(j+.5)/steps)
            if mid.distance_to(last)>270.:
                d.focus(mid,true)
                await physics_frame
                await physics_frame
                last=mid
            var y:float=roads.deck_height(mid,id)
            q.transform=Transform3D(rot,Vector3(mid.x,y+.86,mid.y))
            samples+=1
            for hit in space.intersect_shape(q):
                var collider=hit.collider
                var kind=collider.get_meta("surface","")
                if kind in ["asphalt","dirt"]: continue
                var label=str(id," ",collider.name," ",collider.global_position.round()," ",kind)
                if blockers.has(label): continue
                blockers[label]=true
                var axis_right:Vector2=Vector2(-axis.y,axis.x)
                var extent:float=box.size.x/2
                var blocked_lanes:=[]
                var n:=maxi(1,roundi(widths[id]/3.5))
                for lane in n:
                    var p:Vector2=mid+axis_right*widths[id]*((lane+.5)/n-.5)
                    box.size=Vector3(1.85,1.2,box.size.z)
                    q.transform=Transform3D(rot,Vector3(p.x,y+.86,p.y))
                    for item in space.intersect_shape(q):
                        if item.collider==collider and not lane in blocked_lanes: blocked_lanes.append(lane)
                box.size=Vector3(extent*2,1.2,box.size.z)
                q.transform=Transform3D(rot,Vector3(mid.x,y+.86,mid.y))
                print("Blocked lanes ",blocked_lanes)
                if blockers.size()<50: print("Obstruction ",name," ",label," near ",mid," parent ",collider.get_parent().name)
                failures+=1
    print(name," cumulative ",samples," obstructions ",blockers.size())
