extends SceneTree
var published:={}
var errors:=0
func mount(id,pack):
    if published.has(id) or not pack.roads: errors+=1
    published[id]=pack
func unmount(id,pack):
    if not is_same(published.get(id),pack): errors+=1
    published.erase(id)
func _initialize():
    var stream=load("res://highway_stream.gd").new()
    var args=OS.get_cmdline_user_args()
    var p:=Vector2(-2939.44,12678.904)
    for pos in [p,Vector2(-9000,-95000),p]:
        stream.update(self,pos,true)
        var expected:bool=pos==p and not "--missing" in args
        if stream.active!=published or published.has("3")!=expected: errors+=1
        if pos==p and stream.available(pos)!=expected: errors+=1
        if stream.active.size()>4: errors+=1
    if "--repair" in args and stream.stats.repairs!=1: errors+=1
    if "--warm" in args and (stream.stats.bytes!=0 or stream.stats.failed or stream.stats.hits==0): errors+=1
    stream.close()
    print("Cache errors ",errors," ",stream.stats)
    quit(int(errors>0))
