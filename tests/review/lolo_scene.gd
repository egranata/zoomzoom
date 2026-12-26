extends SceneTree
var game
var failures := 0

func _initialize():
    begin.call_deferred()

func check(value: bool, label: String):
    print("OK " if value else "FAIL ",label)
    failures += int(not value)

func wait_ticks(n:int):
    for i in n: await physics_frame

# Move the test fixture directly to stress the streamer. Players
# select a new location only by ending the drive at the launcher.
func place_fixture(index:int,frames:=10):
    game.approach=index
    game.car.start_transform=game.district.spawn(index)
    game.car.recover()
    game.heading=-game.car.start_transform.basis.z
    await wait_ticks(frames)

func tap(key:Key):
    for state in [true,false]:
        var event := InputEventKey.new()
        event.physical_keycode=key
        event.keycode=key
        event.pressed=state
        Input.parse_input_event(event)
        Input.flush_buffered_events()
    await wait_ticks(10)

func route_test():
    var corridor := JSON.parse_string(FileAccess.get_file_as_string("res://corridor.json")) as Dictionary
    game.district.driver=null
    var focus:=Vector2.INF
    var route: Array = corridor.route
    var query := PhysicsRayQueryParameters3D.new()
    query.exclude=[game.car.get_rid()]
    var world = root.world_3d.direct_space_state
    var count := 0
    var gaps := 0
    var bad := []
    var total := 0.
    for i in range(1,route.size()):
        var a := Vector2(route[i-1][0],route[i-1][1])
        var b := Vector2(route[i][0],route[i][1])
        if a.distance_to(focus)>180:
            focus=a
            game.district.focus(a,true)
            await physics_frame
            await physics_frame
        var length := a.distance_to(b)
        total+=length
        var n := maxi(1,ceili(length/1.0))
        for j in n+1:
            for offset in [-2.5,-1.75,-0.8,0.0,0.8,1.75,2.5]:
                var p := a.lerp(b,float(j)/n) + a.direction_to(b).orthogonal()*float(offset)
                var y: float = game.district.elevation(p.x,p.y)
                query.from=Vector3(p.x,y+1.5,p.y)
                query.to=Vector3(p.x,y-2,p.y)
                var hit = world.intersect_ray(query)
                count+=1
                if not hit or hit.collider.get_meta("surface","")!="asphalt":
                    if bad.size()<6: bad.append([p, y,hit.get("position"),hit.get("collider")])
                    gaps+=1
    print(total," m ", count, " samples. First bad hits ",bad)
    check(gaps==0,"%d missed asphalt on highway" % gaps)

func begin():
    game = load("res://main.tscn").instantiate()
    root.add_child(game)
    await wait_ticks(30)
    var m = game.street_map
    check(game.location.visible and "BROOKS" in game.location.text.to_upper(),"start shows Brooks")
    await tap(KEY_M)
    check(m.visible and game.location.visible,"map and location visible together")
    check(not m.get_global_rect().intersects(Rect2(420,200,440,470)),"map clear of chase and overhead car")
    for key in [KEY_3,KEY_4,KEY_5,KEY_6,KEY_1,KEY_2]:
        await place_fixture(key-KEY_1)
        await wait_ticks(30)
        var name = game.location.text.to_upper()
        var expected = "BROOKS" if key in [KEY_1,KEY_2,KEY_5] else ("RESERVE" if key in [KEY_3,KEY_4] else "93")
        print(key," ",game.car.position," ",name)
        check(expected in name and game.car.surface=="asphalt","HUD matches paved spawn")
    check("BROOKS" in m.road_label(Vector2.ZERO,Vector2(1,-.51).normalized()).to_upper(),"eastbound intersection label")
    check("RESERVE" in m.road_label(Vector2.ZERO,Vector2.DOWN).to_upper(),"southbound intersection label")
    var far := m.road_label(Vector2(5000,10000),Vector2.DOWN) as String
    print("Far ",far)
    check("46." in far and "-113." in far,"WGS84 fallback")
    var near := m.road_label(Vector2(-25,-110),Vector2.DOWN) as String
    print("Near ",near)
    check("NEAR SOUTH RESERVE" in near.to_upper(),"nearby named road")
    await tap(KEY_M)
    check(not m.visible, "map closes")
    await route_test()
    print("Lolo scene failures ",failures)
    quit(int(failures>0))
