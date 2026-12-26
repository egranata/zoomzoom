# Keyboard-only test driver following the lane curves at maneuvering speed.
extends SceneTree

var district
var failures := 0

func _initialize():
    begin.call_deferred()

func drive(line: Array, name: String):
    var path := Curve2D.new()
    path.bake_interval = 0.18
    for xy in line:
        path.add_point(Vector2(xy[0],xy[1]))
    var length := path.get_baked_length()
    var start := path.sample_baked(0)
    district.focus(start,true)
    await physics_frame
    var direction := start.direction_to(path.sample_baked(.8))
    var finish := path.sample_baked(length)
    var out := path.sample_baked(length-.8).direction_to(finish)
    path.add_point(finish+out*8)
    var car = load("res://car.gd").new()
    car.position = Vector3(start.x,district.elevation(start.x,start.y)+.55,start.y)
    car.rotation.y = atan2(-direction.x,-direction.y)
    root.add_child(car)
    var max_error := 0.0
    var dirt_ticks := 0
    var arrived := false
    for i in 1700:
        await physics_frame
        if i<25: continue
        var pos := Vector2(car.position.x,car.position.z)
        var offset := path.get_closest_offset(pos)
        max_error = maxf(max_error,pos.distance_to(path.sample_baked(offset)))
        if car.surface=="dirt": dirt_ticks += 1
        if offset>=length:
            arrived = true
            break
        var axis := -Vector2(car.basis.z.x,car.basis.z.z).normalized()
        var rear := pos-axis*1.33
        var target := path.sample_baked(offset+2.4)
        var diff := target-rear
        var steer := -atan(2*2.66*axis.cross(diff)/diff.length_squared())
        var error: float = steer - car.steer
        var steer_command := signf(error) if absf(error)>0.018 else 0.0
        car.command(car.speed_mps<2.4,false,steer_command>0,steer_command<0,false)
    var ok := arrived and max_error < 1.5 and dirt_ticks == 0
    print("OK " if ok else "FAILED ",name," max error ",max_error," dirt ",dirt_ticks," arrived ",arrived)
    failures += int(not ok)
    car.queue_free()
    await physics_frame

func begin():
    district = load("res://missoula.gd").new()
    root.add_child(district)
    await physics_frame
    if "--crossings" in OS.get_cmdline_user_args():
        var start=district.spawn(10).origin
        var matched:=0
        for c in district.data.connectors:
            if c.from=="1223093354" and c.to=="1246763545" and c.from_lane==1:
                var approach=[[start.x,start.z]]+c.points+[[3605.495,-4258.855],[3612.605,-4263.869]]
                await drive(approach,"Higgins to East Alder")
                matched+=1
        quit(int(failures>0 or matched!=1))
        return
    var tested := 0
    var lolo := 0
    for c in district.data.connectors:
        if c.junction == "7579296340":
            await drive(c.points,"%s[%d] %s" % [c.from,c.from_lane,c.turn])
            tested += 1
        if c.junction == "44806155":
            var approach := Vector2(c.points[0][0], c.points[0][1])
            var next := Vector2(c.points[1][0], c.points[1][1])
            var exit := Vector2(c.points[-1][0], c.points[-1][1])
            var prev := Vector2(c.points[-2][0], c.points[-2][1])
            var a := approach + next.direction_to(approach)*5
            var b := exit + prev.direction_to(exit)*5
            await drive([[a.x,a.y]] + c.points + [[b.x,b.y]],"Lolo %s[%d] %s to %s" % [c.from,c.from_lane,c.turn,c.to])
            lolo += 1
    print("Lolo connectors ",lolo)
    for road in district.data.roads:
        if road.id == "361929225":
            await drive(road.points,"SW slip")
            tested += 1
    print("Paths ",tested," failures ", failures)
    quit(int(failures>0 or tested!=17 or lolo<12))
