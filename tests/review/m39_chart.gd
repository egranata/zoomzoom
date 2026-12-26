extends SceneTree
const Geo=preload("res://places/geo.gd")
const Chart=preload("res://places/chart.gd")
const Builder=preload("res://live/mesh.gd")
const District=preload("res://live/district.gd")
var errors:=0
var probes:=0

class Ramp:
	var bounds:=Rect2i(-5000,-5000,10000,10000)
	func at(x:float,y:float):return x*.02+y*.01

func check(ok:bool,reason:String):
	probes+=1
	if not ok:
		if errors<12: printerr("FAIL ",reason)
		errors+=1

func _initialize(): run.call_deferred()

func run():
	for id in [0,100,200]:
		var chart=Chart.new(id,Ramp.new())
		var center:=chart.cell(Vector2.ZERO)
		for x in range(-25,26,5):
			for y in range(-25,26,5):
				var key:=center+Vector2i(x,y)
				var base:=chart.base(key)
				for q in [Vector2.ZERO,Vector2(.01,.01),Vector2(-.01,-.01),Vector2(-.01,.01),Vector2(.01,-.01)]:
					var expected:=key-Vector2i(int(q.x<0),int(q.y<0))
					check(chart.cell(base+q)==expected,"ownership near "+str(key)+" offset "+str(q))
				var extent:=chart.base(key+Vector2i.ONE)-base
				var mid:=base+extent*.5
				check(chart.cell(mid)==key,"center inverse")
		for n in [0.,.01,100.,479.99,480.,481.]:
			var v:=chart.height(Vector2(5000.+n,0),chart.datum+120)
			check(v>=99.999 and v<=120.001,"out of range seam height")
			if n<=.01:check(absf(v-100.)<.001,"datum seam start")
			if n>=479.99:check(absf(v-120.)<.001,"raw datum seam end")
	var c:=Chart.new(200,Ramp.new())
	# Synthetic coverage spans disconnected islands and both coordinate signs.
	c.owned={Vector2i(-1,-1):true,Vector2i(1,-1):true}
	var raw:=[ [0.,.5],[1.,.5],9,"primary","test",{"lines":[0]},1 ]
	for pair in [[Vector2(-500,-10),Vector2(750,-10)],[Vector2(750,-10),Vector2(-500,-10)]]:
		var pieces:=c.outside(raw,pair[0],pair[1])
		var length:=0.
		for piece in pieces:
			var u:float=piece[0][0]
			var v:float=piece[1][0]
			length+=v-u
			check(v>u and not c.installed(pair[0].lerp(pair[1],(u+v)*.5)),"duplicate or inverted segment")
			check(piece[5].is_empty(),"stale marking on clipped segment")
		check(absf(length-.6)<.0001,"wrong split fraction")
	check(not raw[5].is_empty(),"shared observation mutated")
	var key:=c.cell(Vector2.ZERO)
	var base:=c.base(key)
	var size:=c.base(key+Vector2i.ONE)-base
	var scene:={"x":key.x,"y":key.y,"heights":[],"roads":[raw],"cover":[],"buildings":[]}
	for i in 4225: scene.heights.append(250.)
	var builder:=Builder.new()
	builder.chart=c
	c.owned={}
	var built:=builder.build(scene,size.x,base,128*1048576)
	check(not built.has("error") and built.counts.asphalt>0 and built.counts.ground==0,"terrain duplicated or road dropped")
	for p in built.meshes.asphalt.get_faces():
		var at:Vector3=p+Vector3(base.x,0,base.y)
		check(absf(at.y-(at.x*.02+at.z*.01+.105))<.001,"road grade seam")
	for x in range(-10,10):
		for y in range(-10,10): c.owned[Vector2i(x,y)]=true
	var core:=Builder.new()
	core.chart=c
	var installed:=core.build(scene,size.x,base,128*1048576)
	check(not installed.roads and not installed.meshes,"installed ownership violated")
	check(not c.needed(key,base+size*.5,150.),"requested covered tile")
	var opts:={"lat":47.623,"lon":-122.336,"quality":0,"online":false,"photo":false,"transfer":0,"memory":100}
	var ext:=District.new(opts)
	root.add_child(ext)
	ext.attach(c,Vector2.ZERO,false)
	ext.driver=RigidBody3D.new()
	ext.add_child(ext.driver)
	ext.driver.position=Vector3(100,1,100)
	check(ext.available(Vector2.ZERO),"covered start blocked")
	var far:=key+Vector2i(5,6)
	var tile:={"cost":75,"version":"t","source_ms":1,"build_ms":1,"meshes":{},"roads":[],"hits":1,"year":0}
	ext.mount(far,tile.duplicate(true))
	ext.mount(key,tile.duplicate(true))
	check(ext.tiles.size()==1 and ext.tiles.has(key) and ext.cost==75,"pressure kept remote tile")
	ext.mount(far,tile.duplicate(true))
	check(ext.tiles.size()==1 and ext.tiles.has(key) and ext.cost==75 and ext.failed.has(far),"pressure removed nearby tile")
	ext.free()
	print("Chart probes ",probes," failures ",errors)
	quit(int(errors>0))
