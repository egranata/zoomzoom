extends SceneTree
var d
var roads
var owner:={}
var failures:=0
var graph_only:=false
var query:=PhysicsRayQueryParameters3D.new()

func _initialize():
    begin.call_deferred()

func extension(name:String)->Dictionary:
    var args=OS.get_cmdline_user_args()
    var root_path="res://m3"
    if "--source-data" in args: root_path=args[args.find("--source-data")+1]
    return JSON.parse_string(FileAccess.get_file_as_string(root_path+"/"+name+".json"))

func index_roads(data):
    for road in data.roads:
        for i in range(1,road.nodes.size()):
            var a=road.nodes[i-1]
            var b=road.nodes[i]
            if road.forward: owner[a+"/"+b]=road.id
            if road.backward: owner[b+"/"+a]=road.id

func audit(name:String,route:Dictionary):
    var space=root.world_3d.direct_space_state
    var last:=Vector2.INF
    var rays:=0
    var gaps:=0
    var errors:=[]
    var peak:=0
    for i in route.ways.size():
        var key=route.ids[i]+"/"+route.ids[i+1]
        if not owner.has(key):
            print("No owner ",key)
            failures+=1
            return
        var a:=Vector2(route.points[i][0],route.points[i][1])
        var b:=Vector2(route.points[i+1][0],route.points[i+1][1])
        var steps:=maxi(1,ceili(a.distance_to(b)/5))
        for j in steps+1:
            var mid:=a.lerp(b,float(j)/steps)
            if mid.distance_to(last)>210.:
                if graph_only: roads.update_focus(mid)
                else: d.focus(mid,true)
                await physics_frame
                await physics_frame
                last=mid
                peak=maxi(peak,roads.active_cells.size())
            if not graph_only and j==0:
                errors.append(absf(d.elevation(a.x,a.y)+964.247395-route.elevations[i]))
            for distance in [-.78,0.,.78]:
                var p:=mid+a.direction_to(b).orthogonal()*float(distance)
                var y:float=roads.deck_height(p,owner[key])
                query.from=Vector3(p.x,y+1.3,p.y)
                query.to=Vector3(p.x,y-2.5,p.y)
                var hit=space.intersect_ray(query)
                rays+=1
                if not hit or hit.collider.get_meta("surface","")!="asphalt":
                    gaps+=1
                    if gaps<8: print("Gap ",name," ",owner[key]," ",p," expected ",y," hit ",hit.get("collider"))
        if i%200==0: print(name," ",i,"/",route.ways.size()," gaps ",gaps)
    print(name," samples ",rays," gaps ",gaps," peak road cells ",peak)
    if errors:
        errors.sort()
        print("3DEP absolute errors m median ",errors[errors.size()/2]," p95 ",errors[floori(errors.size()*.95)]," maximum ",errors[-1])
    failures+=int(gaps!=0)

func begin():
    var args=OS.get_cmdline_user_args()
    var routes=JSON.parse_string(FileAccess.get_file_as_string(args[-1]))
    graph_only="--road-only" in args
    var city=JSON.parse_string(FileAccess.get_file_as_string("res://city.json"))
    index_roads(city)
    if graph_only:
        roads=load("res://roads.gd").new()
        root.add_child(roads)
        roads.build(city,func(_x,_z):return 0.)
        roads.set_process(false)
    else:
        d=load("res://missoula.gd").new()
        root.add_child(d)
        roads=d.roads
    for leg in ["south","north"]:
        if "--south" in args and leg!="south" or "--north" in args and leg!="north": continue
        var name="bitterroot" if leg=="south" else "mission"
        var data=extension(name)
        index_roads(data)
        if graph_only: roads.inject_chunk(name,data)
        await audit(leg,routes[leg])
        await audit(leg+"_return",routes[leg+"_return"])
        if graph_only: roads.retire_chunk(name)
    print("Surface failures ",failures)
    quit(int(failures>0))
