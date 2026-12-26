extends SceneTree
# Separate rolling tests on each carriageway, including the first ramp.
# Steering targets are frozen to the pre-migration 93 and I-90 geometry.
const ROUTES := {
    "west": [[-4374.2,-11212.2],[-4415.1,-11229.8],[-4456.4,-11246.5],[-4497.5,-11259.9],[-4539.5,-11273.3],[-4587.3,-11285.5],
        [-4632.3,-11295.6],[-4790.3,-11328],[-4983.5,-11369.8],[-5126,-11406.5],[-5175.8,-11421.6],[-5222.9,-11436.8],
        [-5305.6,-11468.5],[-5416.3,-11517.7],[-5471.7,-11547],[-5526.8,-11578.4],[-5592,-11618.8],[-5639.8,-11651.1],
        [-5715.8,-11707.6],[-6180.3,-12093.1],[-6217.6,-12123.3],[-6445.4,-12314.7],[-6504.3,-12362.3],[-6558.5,-12408],
        [-6597.9,-12443.4],[-6771.9,-12584.1],[-6890.4,-12684.7],[-7120.9,-12877]],
    "east": [[-7202.4,-12916.6],[-7022.3,-12769.4],[-6907.2,-12670.3],[-6830.7,-12605.7],[-6783.4,-12568.1],[-6727.7,-12520.4],
        [-6481.7,-12315.5],[-6450.7,-12288.8],[-6224.8,-12100.3],[-6186,-12068.7],[-5670,-11641.3],[-5621.4,-11600.6],
        [-5543.6,-11534.2],[-5492.7,-11492],[-5451.4,-11464.2],[-5398.5,-11432.7],[-5352.5,-11406.3],[-5309.9,-11385],
        [-5271,-11369.6],[-5229.8,-11355.4],[-5189.7,-11342.7],[-5148.2,-11332.8],[-5093.3,-11323.7],[-5044.3,-11316.8],
        [-4815.1,-11289.9],[-4713.7,-11277.3],[-4657.5,-11268.6],[-4604.2,-11257.1],[-4552,-11244.8],[-4509.7,-11231],
        [-4473.5,-11218.3],[-4423.1,-11198.8],[-4374.3,-11176.9],[-4325.5,-11153.4]],
    "south": [[-3048.0,11800],[-3007.95,12115.618],[-2939.44,12678.90],[-2938.23,12688.85],[-2837.21,13500.21]],
    "north": [[-2837.21,13500.21],[-2938.23,12688.85],[-2939.44,12678.90],[-3007.95,12115.618],[-3048.0,11800]]
}
var game
var failed:=0
var keys:={}

func _initialize(): begin.call_deferred()

func key(code:Key,down:bool):
    if keys.get(code,false)==down: return
    keys[code]=down
    var event:=InputEventKey.new()
    event.keycode=code
    event.physical_keycode=code
    event.pressed=down
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func traverse(id:String,missing:bool):
    var line:=Curve2D.new()
    for xy in ROUTES[id]: line.add_point(Vector2(xy[0],xy[1]))
    var length:=line.get_baked_length()
    var car=game.car
    var d=game.district
    var start:=line.sample_baked_with_rotation(0.)
    var offset:=1.75 if id in ["east","west"] else -5.25
    var p:=start.origin+start.y*offset
    d.focus(p,true)
    car.start_transform=Transform3D(Basis(Vector3.UP,atan2(-start.x.x,-start.x.y)),Vector3(p.x,d.elevation(p.x,p.y)+.55,p.y))
    car.recover()
    for i in 40: await physics_frame
    var rough:=0
    var lost:=0
    var error:=0.
    var step:=0.
    var prev:Vector3=car.position
    var distance:=0.
    for tick in 14000:
        await physics_frame
        p=Vector2(car.position.x,car.position.z)
        step=maxf(step,prev.distance_to(car.position))
        prev=car.position
        distance=line.get_closest_offset(p)
        if paused or distance>length-40: break
        var lane:=line.sample_baked_with_rotation(distance)
        error=maxf(error,p.distance_to(lane.origin+lane.y*offset))
        if error>4 or step>1: break
        if car.surface!="asphalt":
            if not rough: print("Off asphalt ",car.position," ",car.surface)
            rough+=1
        if not game.street_map.inside(p) or not d.available(p): lost+=1
        var target:=line.sample_baked_with_rotation(distance+18)
        var axis:=-Vector2(car.basis.z.x,car.basis.z.z).normalized()
        var aim:=target.origin+target.y*offset-p+axis*1.33
        var angle:float=-atan(5.32*axis.cross(aim)/aim.length_squared())-car.steer
        key(KEY_W,car.speed_mps<23)
        key(KEY_A,angle>.002)
        key(KEY_D,angle<-.002)
    for code in keys.keys(): key(code,false)
    # The physics_frame signal precedes the game guard for this tick.
    var reached:=not paused and distance>length-40
    if missing:
        reached=paused and distance>80 and not d.available(p) and car.surface=="asphalt"
        reached=reached and (p.y<12115.6 if id=="south" else p.x> -4632.3)
    var ok:=reached and rough==0 and lost<=(1 if missing else 0) and step<1 and error<1.5
    print("OK " if ok else "FAIL ",id," last ",p," m ",distance," lane error ",error," step ",step," unpaved ",rough," lost ",lost," paused ",paused)
    failed+=int(not ok)

func begin():
    game=load("res://main.tscn").instantiate()
    root.add_child(game)
    for i in 30: await physics_frame
    var args:=OS.get_cmdline_user_args()
    for id in ROUTES:
        if "--missing" in args and not id in args: continue
        await traverse(id,"--missing" in args)
        if paused: break
    print("Requests ",game.district.stream.attempts," stream ",game.district.stream.stats)
    quit(int(failed>0))
