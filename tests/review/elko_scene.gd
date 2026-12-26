extends SceneTree
var district
var roads
var issues:={}
var rays:=0
var sweeps:=0
var peak:=0
var positions:=0
var last:=Vector2.INF
var residuals:=[]
var space:PhysicsDirectSpaceState3D

func _initialize(): begin.call_deferred()

func issue(code:String,point:Vector2,note):
    if not issues.has(code): print("FAIL ",code," at ",point," ",note)
    issues[code]=issues.get(code,0)+1

func audit(name:String,path):
    var sweep:=PhysicsShapeQueryParameters3D.new()
    var box:=BoxShape3D.new()
    sweep.shape=box
    var query:=PhysicsRayQueryParameters3D.new()
    var prior:=Vector3.INF
    for i in path.ways.size():
        var id:String=path.ways[i]
        var a:=Vector2(path.points[i][0],path.points[i][1])
        var b:=Vector2(path.points[i+1][0],path.points[i+1][1])
        var axis:=a.direction_to(b)
        var length:=a.distance_to(b)
        var steps:=maxi(1,ceili(length/3))
        residuals.append(float(path.elevations[i])-district.elevation(a.x,a.y))
        for j in steps:
            var mid:=a.lerp(b,(j+.5)/steps)
            if mid.distance_to(last)>240:
                district.focus(mid,true)
                await physics_frame
                await physics_frame
                last=mid
                positions+=1
                peak=maxi(peak,district.stream.active.size())
            if not district.available(mid) or not roads.by_id.has(id) or not roads.loaded.has(id):
                issue("missing "+id,mid,name)
                continue
            if j==0 or j==steps-1:
                for endpoint in [a,b]:
                    if endpoint.distance_to(mid)>1.6: continue
                    var target:float=roads.deck_height(endpoint,id)
                    query.from=Vector3(endpoint.x,target+1.25,endpoint.y)
                    query.to=Vector3(endpoint.x,target-1.25,endpoint.y)
                    var seam=space.intersect_ray(query)
                    rays+=1
                    if not seam or seam.collider.get_meta("surface","")!="asphalt":
                        issue(id+" seam",endpoint,seam.get("collider"))
            var h:float=roads.deck_height(mid,id)
            var width:float=roads.by_id[id].width
            box.size=Vector3(maxf(1.8,width-.6),1.2,length/steps+.05)
            sweep.transform=Transform3D(Basis(Vector3.UP,atan2(axis.x,axis.y)),Vector3(mid.x,h+.86,mid.y))
            sweeps+=1
            for hit in space.intersect_shape(sweep):
                var body=hit.collider
                if body.get_meta("surface","") not in ["asphalt","dirt"]:
                    issue(id+" obstacle "+str(body.name),mid,[body.global_position,name])
            for offset in [0.,maxf(0,width*.5-.85),-maxf(0,width*.5-.85)]:
                var p:=mid+axis.orthogonal()*float(offset)
                var y:float=roads.deck_height(p,id)
                query.from=Vector3(p.x,y+1.25,p.y)
                query.to=Vector3(p.x,y-1.25,p.y)
                var hit=space.intersect_ray(query)
                rays+=1
                if hit and offset==0.:
                    var p3:Vector3=hit.position
                    if prior.is_finite() and absf(p3.y-prior.y)>.2+.14*mid.distance_to(Vector2(prior.x,prior.z)):
                        issue(id+" steep",mid,[prior,p3])
                    prior=p3
                if not hit or hit.collider.get_meta("surface","")!="asphalt":
                    issue(id+" asphalt",p,hit.get("collider"))
    if name in ["east","west"]: print(name," cumulative rays ",rays," issues ",issues.size())

func begin():
    var args=OS.get_cmdline_user_args()
    var paths=JSON.parse_string(FileAccess.get_file_as_string(args[-1]))
    district=load("res://missoula.gd").new(true)
    root.add_child(district)
    await physics_frame
    roads=district.roads
    space=root.world_3d.direct_space_state
    for name in paths:
        if "--ramps" in args and not name.begins_with("ramp"): continue
        if "--main" in args and name.begins_with("ramp"): continue
        await audit(name,paths[name])
    residuals.sort()
    var datum:float=residuals[residuals.size()/2]
    var deviations=residuals.map(func(value):return absf(value-datum))
    deviations.sort()
    print("Elevation datum estimate ",datum," p95 ",deviations[int(.95*deviations.size())]," max ",deviations[-1])
    print("Rays ",rays," boxes ",sweeps," focuses ",positions," peak active ",peak," cache ",district.stream.stats)
    print("Issues ",issues)
    quit(int(not issues.is_empty() or sweeps==0 or district.stream.stats.failed>0))
