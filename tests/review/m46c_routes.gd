extends SceneTree
const District = preload("res://missoula.gd")
const Router = preload("res://places/router.gd")
const AREAS = {
	Vector2(1030,-2210): {
		"4637363":["105682808","428222730","608025479"],
		"1067912205":["446010582","1463631927"]},
	Vector2(12125,4745): {
		"31884787":["4744435","31885406","34575650","621898603"],
		"4744435":["31884787","31885406","34575650","621898603"]}
}
var failures := 0
var checks := 0
func _initialize(): run.call_deferred()
func check(ok:bool,msg:String):
	checks+=1
	if not ok:
		printerr("FAIL ",msg)
		failures+=1

func point(p:Array) -> Vector2:
	return Vector2(p[0],p[1])

func test(d,site:Vector2):
	var roads:Dictionary=d.roads.by_id
	var heights := {}
	for r in roads.values():
		for j in r.nodes.size():
			var p:=point(r.points[j])
			if p.distance_to(site)>310.: continue
			var h:float=d.roads.deck_height(p,r.id)
			var k:String = r.nodes[j]
			if k in heights:
				check(absf(h-heights[k])<.02,"uneven deck "+r.id+" node "+k+" height "+str(h)+" vs "+str(heights[k]))
			else: heights[k]=h
	for id in AREAS[site]:
		var r:Dictionary=roads[id]
		var a:=point(r.points[0]).lerp(point(r.points[1]),.3)
		var b:=point(r.points[-2]).lerp(point(r.points[-1]),.7)
		check("length" in Router.new().solve(a,b,[[r]]),"missing "+id)
		check("error" in Router.new().solve(b,a,[[r]]),"wrong way "+id)
		for permission in ["covered","motorcar","access"]:
			var copy:=r.duplicate(true)
			match permission:
				"covered": copy.erase("covered")
				"motorcar": copy.tags.motorcar="no"
				"access": copy.tags.access="private"
			check("error" in Router.new().solve(a,b,[[copy]]),"ignored "+permission+" "+id)
		for other in AREAS[site][id]:
			var road:Dictionary=roads[other]
			var c:=point(road.points[0]).lerp(point(road.points[1]),.25)
			var e:=point(road.points[-2]).lerp(point(road.points[-1]),.75)
			check("length" in Router.new().solve(c,e,[[road]]),"inactive crossing "+other)
			check("error" in Router.new().solve(a,e,[[r,road]]),"phantom exit "+id+" to "+other)
			check("error" in Router.new().solve(c,b,[[road,r]]),"phantom entry "+other+" to "+id)
func run():
	if not OS.get_environment("XDG_DATA_HOME"):
		quit(2)
		return
	var d=District.new(false,true)
	root.add_child(d)
	for site in AREAS:
		d.focus(site,true)
		test(d,site)
		print(site," checks ",checks," failures ",failures)
	d.free()
	quit(int(failures>0 or checks<59))
