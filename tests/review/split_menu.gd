extends SceneTree

# Exercise the production menu and game through pointer events, including clicks
# that would have triggered the old left-side map.
const AREAS := ["Missoula","Seattle","Elko","Highway","Track"]
const ROWS := {
    "Missoula":["XXX","Coffee","Bridge","Brooks","Limits","Lolo"],
    "Seattle":["Union","Lake","Fourth","Floating","Mercer","Needle","Wheel"],
    "Elko":["ElkoEast","ElkoWest","ElkoHills","ElkoCity"],
    "Highway":["South","Hamilton","North","Polson"],
    "Track":["Circuit"]
}
var failures:=0
var game
var launches:=[]
var unavailable:="--without-seattle" in OS.get_cmdline_user_args()

func _initialize(): run.call_deferred()

func check(ok:bool,msg:String):
    if not ok:
        printerr("FAIL ",msg)
        failures+=1

func pointer(p:Vector2,down:bool,key:=MOUSE_BUTTON_LEFT):
    var motion:=InputEventMouseMotion.new()
    motion.position=p
    motion.global_position=p
    root.push_input(motion,true)
    var ev:=InputEventMouseButton.new()
    ev.position=p
    ev.global_position=p
    ev.button_index=key
    ev.pressed=down
    root.push_input(ev,true)

func click(p:Vector2,key:=MOUSE_BUTTON_LEFT):
    pointer(p,true,key)
    pointer(p,false,key)

func rect(id:String)->Rect2:
    var results=game.menu.find_children(id,"Button",true,false)
    check(results.size()==1,"expected one "+id)
    if results.size()!=1: return Rect2()
    return results[0].get_global_rect()

func validate(area:String):
    check(game.menu!=null and not game.running and not game.car and not game.district and launches.is_empty(),"browsing started drive")
    var view:=root.get_visible_rect()
    var half:=view.get_center().x
    var seen:=[]
    var bounds:=[]
    for b in game.menu.find_children("*","Button",true,false):
        if not b.is_visible_in_tree(): continue
        var box:Rect2=b.get_global_rect()
        var id:=str(b.name)
        check(box.has_area() and view.encloses(box),"outside viewport "+id)
        check(b.disabled==(unavailable and id=="Seattle"),"wrong availability "+id)
        if id in AREAS: check(b.button_pressed==(id==area),"highlight "+id+" after "+area)
        for other in bounds: check(not box.intersects(other),"overlap "+id)
        bounds.append(box)
        if id in AREAS or id=="World": check(box.end.x<=half,"scenery on right "+id)
        else: check(box.position.x>=half,"other action on left "+id)
        seen.append(id)
    var expected:=AREAS.duplicate()
    expected.append("World")
    if area: expected.append_array(ROWS[area])
    if area and area!="Track": expected.append("PrepareTrip")
    seen.sort()
    expected.sort()
    check(expected==seen,"visible controls after "+area+" "+str(seen))

func escape():
    for press in [true,false]:
        var ev:=InputEventKey.new()
        ev.keycode=KEY_ESCAPE
        ev.physical_keycode=KEY_ESCAPE
        ev.pressed=press
        root.push_input(ev,true)
    for i in 4: await process_frame

func run():
    root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
    root.size=Vector2i(1280,720)
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    await process_frame
    if unavailable:
        validate("")
        for area in ["Missoula","Elko","Highway","Track"]:
            click(rect(area).get_center())
            click(rect("Seattle").get_center())
            await process_frame
            validate(area)
        print("Missing catalog failures ",failures)
        quit(int(failures!=0))
        return
    for launch in ["Fourth","Circuit"]:
        game.menu.selected.connect(func(id): launches.append(id))
        launches.clear()
        validate("")
        if failures: quit(1); return
        click(root.get_visible_rect().size*Vector2(.7,.28))
        var chosen:=""
        for viewport in [Vector2i(1280,720),Vector2i(820,1024),Vector2i(1600,450),Vector2i(640,360)]:
            root.size=viewport
            await process_frame
            validate(chosen)
            for area in ["Highway","Seattle","Seattle","Track","Missoula","Elko","Missoula","Track","Seattle"]:
                var tab:=rect(area)
                click(tab.position+tab.size*Vector2(.12,.4))
                chosen=area
                validate(chosen)
            # Cancel a drag across the divider in both directions.
            var from:=rect("Fourth").get_center()
            var to:=rect("Missoula").get_center()
            pointer(from,true)
            pointer(to,false)
            pointer(to,true)
            pointer(from,false)
            click(from,MOUSE_BUTTON_RIGHT)
            await process_frame
            validate(chosen)
            print(launch," viewport ",root.get_visible_rect().size," errors ",failures)
            if failures: quit(1); return
        var other:=rect("Elko").get_center()
        if launch=="Circuit": click(rect("Track").get_center())
        var row:=rect(launch)
        var at:=row.position+row.size*Vector2(.92,.67)
        click(at)
        click(other)
        click(at)
        for tick in 45: await physics_frame
        check(launches==[202 if launch=="Fourth" else -1],"multiple launches or wrong start "+str(launches))
        check(game.menu==null and game.running and game.car!=null and not paused,"drive active")
        check(root.find_children("*","RigidBody3D",true,false).size()==1,"single vehicle")
        if failures: quit(1); return
        var p:=Vector2(game.car.position.x,game.car.position.z)
        if launch=="Fourth":
            check(game.district.seattle and game.approach==2 and p.distance_to(Vector2(-85,1374))<2,"wrong Seattle spawn")
        else:
            check(game.district==null and p.distance_to(Vector2(2.5,0))<2,"wrong circuit spawn")
        print(launch," launched ",launches," at ",p)
        await escape()
        check(paused,"pause drive")
        await escape()
        launches.clear()
        validate("")
    print("Split review failures ",failures)
    quit(int(failures!=0))
