extends SceneTree

const Geo=preload("res://places/geo.gd")
const Highway=preload("res://places/highway.gd")
var frame:={"mercator":true,"lon":-116.25,"lat":43.61,"east_per_degree":80590.,"north_per_degree":111319.49}
var failures:=0
var checks:=0

func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		printerr("FAIL ",msg)
		failures+=1

func at(x:float):
	var p:=Geo.unproject(frame,Vector2(x,0))
	return [p.lon,p.lat]

func step(points:Array,kind:String)->Dictionary:
	return {"geometry":{"type":"LineString","coordinates":points},"name":"River Road","maneuver":{"type":kind,"modifier":"right"}}

func reply(steps:Array):
	return JSON.stringify({"code":"Ok","routes":[{"legs":[{"steps":steps}]}]},"",true,true).to_utf8_buffer()

func _initialize():
	for x in [-2450000.,-158000.,0.,126600.,1480000.]:
		for y in [-2000000.,-112000.,0.,35000.,2100000.]:
			var p:=Vector2(x,y)
			check(Geo.project(frame,Geo.unproject(frame,p)).distance_to(p)<.51,"projection "+str(p))
	var route:=Highway.new(frame,Vector2.ZERO,Geo.unproject(frame,Vector2(40000,0)))
	var first:=step([at(0),at(10000)],"depart")
	var last:=step([at(10000),at(40000)],"off ramp")
	var ok:=route.parse(reply([first,last]))
	check(ok.get("points",[]).size()==3 and ok.get("turns",{}).get(1,"").begins_with("Exit right") and absf(ok.length-40000)<.01,"valid OSRM steps")
	for broken in [[],[false],[first,{}],[first,step([at(10000),[false,0]],"turn")],[first,step([at(10000),[0,89]],"turn")],[step([at(91),at(40000)],"depart")],[step([at(0),at(39759)],"depart")],[step([at(0),at(51000),at(40000)],"depart")]]:
		check(not route.parse(reply(broken)),"accepted malformed or distant route")
	var gap:=step([at(24000),at(40000)],"turn")
	check(not route.parse(reply([first,gap])),"invented 14 km road between disconnected maneuver geometries")
	var too_big:=PackedByteArray()
	too_big.resize(Highway.LIMIT+1)
	check(not route.parse(too_big),"size limit")
	print("Long route checks ",checks," failures ",failures)
	quit(int(failures>0))
