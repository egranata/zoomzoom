extends SceneTree

# Ordered ways read from the two I-5 bores and Fairview approaches in the source.
const SHARED = "331765682 393047819 990457910 22768205 "
const PATHS = {
    "south": SHARED+"402084476 402084479 169473876 22768206 1442763520 105806396 778179308",
    "north": SHARED+"22768213 1483717350 1483717349 465971493 51475826",
    "exit": "22768208 22768212 22768211 22768210 22768209 1093820177 393047828 393047829 263595926",
    "south_exit": "106927593 393047830 1093820177 393047828 393047829 263595926",
}
const OVER = {
    "22768206":["332357213","4755256","402084473"],
    "22768212":["533094634","4755256","402084473"],
    "465971493":["47283415","107327846","402084473"],
    "1483717349":["22768210"],
    "106927593":["47283415"]
}
var failures:=0
var game
var car
var d
var roads
var checks:=0
var done:={}
var obstructions:={}
var bad:=0
var worst:=0.
var clearance:=INF

func _initialize(): run.call_deferred()

func check(ok:bool,msg:String):
    if not ok:
        if failures<20: print("FAIL ",msg)
        failures+=1

func vec(pt:Array) -> Vector2:
    return Vector2(pt[0],pt[1])

func ray(p:Vector2,a:float,b:float):
    checks+=1
    var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,a,p.y),Vector3(p.x,b,p.y))
    query.exclude = [car.get_rid()]
    return root.world_3d.direct_space_state.intersect_ray(query)

func sample(r):
    var path:=Curve2D.new()
    for point in r.points: path.add_point(vec(point))
    var slope:=0.
    var where:Vector2
    for lane in int(r.lanes):
        var offset:float = r.width*((lane+.5)/r.lanes-.5)
        var last:=INF
        for step in floori(path.get_baked_length()):
            var f:=path.sample_baked_with_rotation(step+.5)
            if f.origin.y < -585 or f.origin.y>430: continue
            var p:=f.origin+f.y*offset
            var y:float=roads.deck_height(p,r.id)
            var side:=p+f.y*.75
            var crossfall:=absf(roads.deck_height(side,r.id)-y)/.75
            if crossfall>slope:
                slope=crossfall
                where=p
            if r.has("bore") and lane==0:
                var roof=ray(p,y+3,y+5.3)
                check(roof and absf(roof.position.y-y-4.85)<.25,"roof missing "+str(p))
                for side_sign in [-1,1]:
                    var wall=PhysicsRayQueryParameters3D.create(Vector3(f.origin.x,y+1,f.origin.y),Vector3(f.origin.x,y+1,f.origin.y)+Vector3(f.y.x,0,f.y.y)*(r.width*.5+2.5)*side_sign)
                    check(not root.world_3d.direct_space_state.intersect_ray(wall).is_empty(),"wall missing "+str(p))
                    checks+=1
            var hit=ray(p,y+.8,y-.8)
            if not hit or hit.collider.get_meta("surface","")!="asphalt":
                if bad<8:
                    print("Missing ",r.id," ",p," ",y," ",hit)
                    for t in [-.1,-.01,.01,.1]:
                        var neighbor = ray(p+f.x*t,y+.8,y-.8)
                        if neighbor: print("  ",t," ",neighbor.collider.get_meta("surface","?")," ",neighbor.position.y-y)
                bad+=1
                continue
            if is_finite(last):
                var dy:float=absf(last-hit.position.y)
                if dy>.20 and dy>worst: print("Step ",dy," m ",r.id," ",p)
                worst=maxf(worst,dy)
            last=hit.position.y
            var obs=ray(p,last+2.2,last+.1)
            if obs:
                var owner = obs.collider.get_path()
                if not obstructions.has(owner):
                    print("Overhead obstruction ",r.id," ",p," ",obs.position.y-last," ",owner)
                obstructions[owner]=obstructions.get(owner,0)+1

    if slope>.13: print("Slope ",r.id," ",slope," at ",where)
    check(slope<.15,"crossfall "+r.id+" "+str(slope))

func decks():
    for k in OVER:
        var low = roads.by_id[k]
        for top in OVER[k]:
            var high=roads.by_id[top]
            var found:=false
            for i in range(1,low.points.size()):
                for j in range(1,high.points.size()):
                    var p=Geometry2D.segment_intersects_segment(vec(low.points[i-1]),vec(low.points[i]),vec(high.points[j-1]),vec(high.points[j]))
                    if p==null: continue
                    found=true
                    var a:float=roads.deck_height(p,k)
                    var b:float=roads.deck_height(p,top)
                    var h0=ray(p,a+.4,a-.4)
                    var h1=ray(p,b+.4,b-.4)
                    check(h0 and h1 and h0.collider.get_meta("surface","")=="asphalt" and h1.collider.get_meta("surface","")=="asphalt","missing vertical pavement "+k+" "+top)
                    if h0 and h1:
                        var diff:float=h1.position.y-h0.position.y
                        print("Crossing ",k," under ",top," gap ",diff)
                        clearance=minf(clearance,diff)
            check(found,"missing crossing "+k+" "+top)
    check(clearance>4.2,"pavement separation "+str(clearance))

func chain(id:String):
    var prev
    for key in PATHS[id].split(" "):
        if not roads.by_id.has(key):
            check(false,"missing way "+key)
            return
        var way=roads.by_id[key]
        if prev:
            var p:=vec(way.points[0])
            check(prev.nodes[-1]==way.nodes[0],"node mismatch "+prev.id+" to "+key)
            var delta:=absf(roads.deck_height(p,prev.id)-roads.deck_height(p,key))
            check(delta<.015,"endpoint gap "+prev.id+" to "+key+" "+str(delta))
        if not done.has(key):
            sample(way)
            done[key]=true
        prev=way

func run():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    await process_frame
    for id in ["Seattle","Missoula","Seattle","Mercer"]:
        var buttons=game.menu.find_children(id,"Button",true,false)
        if not buttons:
            print("FAIL missing button ",id)
            quit(1)
            return
        buttons[0].pressed.emit()
    for t in 7: await process_frame
    d=game.district
    car=game.car
    check(game.approach==4 and d.seattle,"Seattle Mercer dispatch")
    check(Vector2(car.position.x,car.position.z).distance_to(Vector2(-36,-173))<2 and -car.basis.z.x>.99,"eastbound Mercer position and heading")
    if "--missing" in OS.get_cmdline_user_args():
        check(paused and game.blocked_spawn and d.stream.attempts==0,"offline start")
        check(not game.retry_scenery(),"retry without data")
        print("Empty cache failures ",failures)
        quit(int(failures>0))
        return
    roads=d.roads
    for t in 25: await physics_frame
    check(not paused and car.surface=="asphalt","on asphalt")
    if "--spawn" in OS.get_cmdline_user_args():
        for t in 340:
            game.pressed="W"
            await physics_frame
        print("Spawn reached ",car.position," speed ",car.speed_mps," surface ",car.surface)
        check(car.position.x>3 and car.surface=="asphalt" and not paused,"Mercer drive")
    else:
        d.driver=null
        d.focus(Vector2(470,-200),true)
        for x in range(0,3):
            for z in range(-3,2):
                d.build_tile(Vector2i(x,z))
        for t in 4: await physics_frame
        for guid in ["22768205","393047829","402084479","1483717350"]:
            var signs=d.find_children("Mercer_"+guid,"Node3D",true,false)
            check(signs.size()==1,"sign "+guid)
            if signs.size()!=1: continue
            var road=roads.by_id[guid]
            var look:=vec(road.points[0]).direction_to(vec(road.points[-1]))
            var heading:=Vector3(look.x,0,look.y)
            var words=signs[0].find_children("*","Label3D",true,false)
            check(words.size()>=2,"missing sign text "+guid)
            for label in words:
                check(label.global_basis.z.dot(heading)<-.99,"backwards sign "+guid)
            if guid=="22768205":
                var labels=words.map(func(label): return label.text)
                check(labels==["I-5  NORTH","Everett","I-5  SOUTH","Portland"],"wrong split destinations")
                if words.size()==4: check(words[0].position.x<words[2].position.x,"reversed split")
        for id in PATHS: chain(id)
        decks()
        check(bad==0,"pavement misses "+str(bad))
        check(obstructions.is_empty(),"headroom "+str(obstructions))
        check(worst<.20,"abrupt grade "+str(worst))
    print("Mercer failures ",failures," ways ",done.size()," rays ",checks," min gap ",clearance," worst step ",worst," hits ",d.stream.stats.hits," bytes ",d.stream.stats.bytes)
    quit(int(failures>0))
