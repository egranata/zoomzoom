extends SceneTree

const Router = preload("res://places/router.gd")
const Geo = preload("res://places/geo.gd")
var failures:=0
var checks:=0
func check(ok:bool,label:String):
	checks+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func v(p:Array)->Vector2:
	return Vector2(p[0],p[1])

func begin(r:Dictionary)->Vector2:
	return v(r.points[0]).lerp(v(r.points[1]),.2)

func finish(r:Dictionary)->Vector2:
	return v(r.points[-2]).lerp(v(r.points[-1]),.8)

func seams(data:Dictionary):
	var grid=preload("res://terrain_grid.gd").new()
	grid.configure({},"res://m3/seattle/terrain.bin",data.terrain)
	check(not grid.samples.is_empty(),"missing terrain")
	var roads=preload("res://roads.gd").new()
	roads.terrain=grid.at
	roads.region="seattle"
	roads.by_id=data.neighbors
	var worst:=0.
	for n in data.ends:
		var heights:={}
		for r in data.neighbors.values():
			var i:int=r.nodes.find(n)
			if i!=-1: heights[r.id]=roads.deck_height(v(r.points[i]),r.id)
		check(heights.size()>=2,"dangling endpoint "+n)
		var gap:float=heights.values().max()-heights.values().min()
		worst=maxf(worst,gap)
		check(gap<.02,"height mismatch at "+n+" "+str(heights))
	print(data.ends.size()," endpoints max height delta ",worst)
	roads.free()

func _initialize():
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("M46D")))
	seams(data)
	var ways:Dictionary=data.ways
	for id in data.private:
		var r:Dictionary=ways[id]
		check("error" in Router.new().solve(begin(r),finish(r),[[r]]),"private routing "+id)
		check(not Geo.nearby([r],begin(r)),"private spawn "+id)
		if r.tags.get("access")=="private": continue
		# Another regional or generated road may reuse an identifier.
		var other:=r.duplicate(true)
		other.nodes[-1]="unrelated"
		check("length" in Router.new().solve(begin(r),finish(r),[[other]]),"overbroad routing exclusion "+id)
		if not r.tags.has("tunnel"):
			check(not Geo.nearby([other],begin(r)).is_empty(),"overbroad spawn exclusion "+id)
	for ids in data.paths:
		var rows:=[]
		for id in ids: rows.append(ways[id])
		var a:=begin(rows[0])
		var b:=finish(rows[-1])
		var result:=Router.new().solve(a,b,[rows])
		check(result.get("length",0.)>0. and result.get("snap",INF)<.01,"unreachable "+str(ids))
		check("error" in Router.new().solve(b,a,[rows]),"wrong way "+str(ids))
		for i in range(1,rows.size()):
			var before:Dictionary=rows[i-1]
			var r:Dictionary=rows[i]
			# A turn ban must break an otherwise legal chain.
			var rule:={"via":r.nodes[0],"from":before.id,"to":r.id,"restriction":"no_right_turn"}
			check("error" in Router.new().solve(a,b,[rows],[rule]),"ignored turn ban "+before.id+" to "+r.id)
	for id in ways:
		var r:Dictionary=ways[id]
		if not r.get("covered") or id in data.private: continue
		var a:=begin(r)
		var b:=finish(r)
		check("length" in Router.new().solve(a,b,[[r]]),"inactive "+id)
		check("error" in Router.new().solve(b,a,[[r]]),"reverse "+id)
		check(not Geo.nearby([r],a),"covered spawn "+id)
		for key in ["covered","motorcar","vehicle","access"]:
			var copy:=r.duplicate(true)
			if key=="covered": copy.erase("covered")
			else: copy.tags[key]="private" if key=="access" else "no"
			check("error" in Router.new().solve(a,b,[[copy]]),"ignored "+key+" "+id)
	for pair in [["635718965","106927268"],["171121268","1217909729"],["4810379","123889282"],["96260963","486260017"]]:
		var lo:Dictionary=ways[pair[0]]
		var hi:Dictionary=ways[pair[1]]
		check("error" in Router.new().solve(begin(lo),finish(hi),[[lo,hi]]),"false join "+str(pair))
	print(checks," checks, ",failures," failures")
	quit(int(failures>0 or checks<270))
