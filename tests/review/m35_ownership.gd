extends SceneTree
# Withhold a pack until after the resident base tile has finished building.
# Run only in an empty disposable XDG_DATA_HOME with --offline-cache.
var failures:=0
func _initialize(): begin.call_deferred()

func check(ok:bool,reason:String):
    if not ok:
        print("FAIL ",reason)
        failures+=1

func begin():
    var d=load("res://missoula.gd").new()
    root.add_child(d)
    for id in ["-3","3"]:
        var key:=Vector2i(-19,-45) if id=="-3" else Vector2i(-13,48)
        var path:String="user://m3/"+d.stream.manifest.bands[id].sha+".bin"
        if not d.stream.offline or FileAccess.file_exists(path) or d.stream.required.has(key):
            print("Fixture needs missing pack and city-owned tile ",key)
            quit(2)
            return
        var p:Vector2=d.tile_center(key)
        d.focus(p,true)
        await physics_frame
        var tile=d.resident[key]
        var count:int=tile.get_child_count()
        var file:=FileAccess.open(path,FileAccess.WRITE)
        file.store_buffer(FileAccess.get_file_as_bytes("res://m3/pack/"+id+".bin"))
        file.close()
        d.focus(p,true)
        await physics_frame
        check(d.stream.active.has(id),"mount after repair "+id)
        print(key," children before ",count," after ",tile.get_child_count())
        check(count>0 and tile.get_child_count()==count,"duplicated city scenery "+str(key))
        d.focus(Vector2.ZERO,true)
        await physics_frame
        check(not d.stream.active.has(id),"retired "+id)
        check(d.catalog.has(key) and d.unbuilt.has(key),"city owner removed "+str(key))
    print("Deferred pack failures ",failures)
    quit(int(failures>0))
