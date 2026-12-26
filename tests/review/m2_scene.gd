extends SceneTree
const CENTER := "7579296340"
var region
var failures := 0

func _initialize():
    begin.call_deferred()

func check(value: bool, label: String):
    print("OK " if value else "FAILED ", label)
    if not value:
        failures += 1

func hit(xz: Vector2):
    return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
        Vector3(xz.x, 5+region.elevation(xz.x,xz.y), xz.y),
        Vector3(xz.x, -3+region.elevation(xz.x,xz.y), xz.y)))

func paved(xz: Vector2) -> bool:
    var result = hit(xz)
    return not result.is_empty() and result.collider.get_meta("surface","") == "asphalt" and abs(result.position.y-region.elevation(xz.x,xz.y)) < 0.035

func begin():
    region = load("res://missoula.gd").new()
    root.add_child(region)
    region.focus(Vector2.ZERO,true)
    await physics_frame
    await physics_frame
    # Sample the common width of each pair of South Reserve segments.
    # Sweep the full skew range of the cut at 5 mm longitudinal increments.
    for seam in [Vector3(0.992,8.75,49.692),Vector3(1.053,10.5,52.204)]:
        var misses := 0
        var total := 0
        var sample := Vector2.ZERO
        for j in range(-84,85):
            var span := floori((seam.y-0.12)*10)
            for k in range(-span,span+1):
                var p := Vector2(seam.x+k*.1,seam.z+j*.005)
                total += 1
                if not paved(p):
                    if not misses: sample=p
                    misses+=1
        check(misses==0, "seam z=%f: %d/%d misses, first %s" % [seam.z, misses,total,sample])
    var roads = region.roads
    var greens := [0,0]
    var both_red := 0
    var conflicts := 0
    for step in range(3000):
        var a = roads.signal_state(float(step)/60, true)
        var b = roads.signal_state(float(step)/60, false)
        if a=="green": greens[0]+=1
        if b=="green": greens[1]+=1
        if a=="red" and b=="red": both_red+=1
        if a!="red" and b!="red": conflicts+=1
    check(conflicts==0 and both_red==240 and greens==[1200,1200],"signal cycle includes clearance and no simultaneous cross-axis green")
    for t in [0.0,20.1,24.9,25.0,45.1,49.9,50.0]:
        roads.elapsed = t
        roads._refresh()
        for group in [true,false]:
            var active = roads.bulbs[group].filter(func(lamp):return lamp.visible)
            check(active.size()>0 and active.size()*3 == roads.bulbs[group].size() and active.all(func(lamp):return lamp.name==roads.signal_state(t,group)), "physical lamp states %s / %s" % [t,group])
    var paths := 0
    for c in region.data.connectors:
        if c.junction != CENTER: continue
        paths += 1
        var missed := 0
        var first := Vector2.ZERO
        for i in range(1,c.points.size()):
            var a = Vector2(c.points[i-1][0],c.points[i-1][1])
            var b = Vector2(c.points[i][0],c.points[i][1])
            var count := maxi(1,ceili(a.distance_to(b)/0.5))
            for j in count+1:
                var center = a.lerp(b,float(j)/count)
                for side in [-0.86,0.0,0.86]:
                    var point = center+(b-a).normalized().orthogonal()*side
                    if not paved(point):
                        if missed==0: first = point
                        missed += 1
        check(missed==0,"lane %s [%d] to %s misses=%d first=%s" % [c.from,c.from_lane,c.to,missed,first])
    check(paths==16, "all center lane connectors sampled")
    for i in 4:
        var pose = region.spawn(i)
        var car = load("res://car.gd").new()
        car.transform = pose
        root.add_child(car)
        var distance := INF
        var best := Vector3.ZERO
        var start = Vector2(pose.origin.x,pose.origin.z).length()
        for tick in 1200:
            car.command(tick>40,false,false,false,false)
            await physics_frame
            var r := Vector2(car.position.x,car.position.z).length()
            if r < distance:
                best = car.position
                distance = r
            if distance<15 and r>36: break
        print("start ",pose.origin," nearest ",best," finish ",car.position)
        check(start>40 and distance<15 and Vector2(car.position.x,car.position.z).length()>35,"unassisted crossing %d" % i)
        car.queue_free()
        await physics_frame
    print("M2 scene failures ",failures)
    quit(int(failures>0))
