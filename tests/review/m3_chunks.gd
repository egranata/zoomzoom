extends SceneTree
var roads
var failures:=0
const ORIGIN:=Vector2(-3010,18010)

func _initialize(): begin.call_deferred()

func check(ok:bool,message:String):
    if not ok:
        failures+=1
        print("FAIL ",message)

func line(id:String,x:int)->Dictionary:
    return {"id":id,"nodes":[id+"A",id+"B"],"points":[[x,18010],[x,20110]],
        "name":"Test "+id,"tags":{"highway":"primary","sidewalk":"no"},
        "lanes":2,"width":7.,"forward":1,"backward":1}

func refresh():
    roads.update_focus(Vector2(-3010,20000))
    await physics_frame
    await physics_frame

func paved(x:float)->bool:
    var q:=PhysicsRayQueryParameters3D.create(Vector3(x,2,20000),Vector3(x,-2,20000))
    var hit=root.world_3d.direct_space_state.intersect_ray(q)
    return not hit.is_empty() and hit.collider.get_meta("surface","")=="asphalt"

func begin():
    roads=load("res://roads.gd").new()
    root.add_child(roads)
    var base=line("base",-3010)
    var joint=line("joint",-2970)
    var left={"roads":[base,joint,line("left",-3000)]}
    var right={"roads":[joint.duplicate(true),line("right",-2940)]}
    roads.build({"roads":[base],"origin":{"id":"0"},"junctions":[],"connectors":[]},func(_x,_z):return 0.)
    await refresh()
    var before:=str(roads.references)
    for i in 5:
        check(paved(-3010) and not paved(-2970),"Initial pavement")
        check(roads.inject_chunk("A",left),"First activation")
        check(not roads.inject_chunk("A",left),"No repeated chunk")
        if i==0:
            # Force an interrupted way commit, then invalidate its owner block.
            roads._load(roads._block(ORIGIN),1)
            check(roads.loading,"Work suspended before retirement")
        check(roads.inject_chunk("B",right),"Second activation")
        await refresh()
        check(paved(-3010) and paved(-3000) and paved(-2970) and paved(-2940),"Four ways after injection")
        var first:="A" if i%2==0 else "B"
        var second:="B" if first=="A" else "A"
        check(roads.retire_chunk(first) and not roads.retire_chunk(first),"Single retirement")
        await refresh()
        check(paved(-2970) and paved(-3010),"Two common ways retained")
        check(paved(-3000)==(first=="B") and paved(-2940)==(first=="A"),"Only unique way retires")
        check(roads.retire_chunk(second),"Final release")
        await refresh()
        check(paved(-3010) and not paved(-3000) and not paved(-2970) and not paved(-2940),"Only base road remains")
        check(roads.chunks.is_empty() and roads.road_refs.is_empty() and roads.by_id.size()==1,"No stale road entries")
        check(str(roads.references)==before,"Exact reverse-index restoration")
    print("Completed five native road release cycles, failures ",failures)
    quit(int(failures>0))
