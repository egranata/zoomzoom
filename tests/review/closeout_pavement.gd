extends SceneTree

const Builder=preload("res://live/mesh.gd")
const WIDTH=1819.125
var failures:=0
var faces:=0
var overhang:=0.
var worst:=0.

func check(ok:bool,reason:String):
	if not ok:
		if failures<4: printerr("FAIL ",reason)
		failures+=1

func _initialize(): run.call_deferred()

func run():
	var terrain:=[]
	for z in 65:
		for x in 65:
			terrain.append(1400.+sin(float(x-z)*.9)*14.+(35. if x==30 else .25*z))
	var before:=terrain.duplicate()
	for reverse in [false,true]:
		var ways:=[]
		for pair in [[[0.,0.],[1.,1.]],[[1.,0.],[0.,1.]],[[.5,0.],[.5,1.]],[[0.,.25],[1.,.25]],[[.499,.999],[.502,.999]],[[.999,0.],[1.,.5]]]:
			if reverse: pair.reverse()
			ways.append([pair[0],pair[1],11.,"primary","Ridge",{},int(reverse)])
		var scene={"heights":terrain,"roads":ways,"buildings":[],"cover":[]}
		var builder=Builder.new()
		var worker:=Thread.new()
		check(worker.start(builder.build.bind(scene,WIDTH,Vector2(87000,-120000),256*1048576))==OK,"worker")
		var tile:Dictionary=worker.wait_to_finish()
		check(tile.has("arrays") and terrain==before,"source mutation")
		Builder.publish(tile)
		var data:PackedVector3Array=tile.meshes.asphalt.get_faces()
		check(data.size()>1000 and data==tile.shapes.asphalt.get_faces(),"shape mismatch")
		for i in range(0,data.size(),3):
			faces+=1
			var a:=data[i]
			var b:=data[i+1]
			var c:=data[i+2]
			for p:Vector3 in [a,b,c,(a+b+c)/3.,a*.69+b*.16+c*.15]:
				overhang=maxf(overhang,maxf(maxf(-p.x,p.x-WIDTH),maxf(-p.z,p.z-WIDTH)))
				worst=maxf(worst,absf(p.y-builder.height(Vector2(p.x,p.z))-.105))
	check(overhang<.001 and worst<.002,"edge or drape tolerance")
	print("Drape faces ",faces," overhang ",overhang," vertical m ",worst," failures ",failures)
	quit(int(failures>0))
