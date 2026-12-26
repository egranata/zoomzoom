extends RefCounted

# A grade extrapolated along each way independently creates several
# intersecting surfaces within the width of a junction. Use one plane
# over the shared pavement, then blend back into each approach.
# [center, rise at node, gradient, full radius, approach limit]
const SITES := [
	[Vector2(946.7,-2245.8),5.19,Vector2(.085,0),10.,31.],
	[Vector2(1045.1,-2245.5),4.67,Vector2(-.085,0),11.,34.],
	[Vector2(1090.8,-2245.2),.78,Vector2(-.085,0),9.,19.],
	[Vector2(1196.7,-2244.7),2.75,Vector2(0,.085),10.,34.],
	[Vector2(1279.4,-2242.2),1.75,Vector2(-.02,.07),8.,20.],
	[Vector2(1300.1,-2226.2),3.97,Vector2(.062,.058),7.,16.],
	[Vector2(1045.4,-2515.),6.42,Vector2(-.04,-.054),9.,26.],
	[Vector2(1198.3,-2080.7),1.99,Vector2(0,-.085),6.,18.],
	[Vector2(11943.2,4679.8),.84,Vector2(-.05,0),26.,52.]
]
const JOINS := {
	"428222727":[0],"1594401858":[0],"13521797":[0],"105682808":[0],
	"428222742":[1],"428222729":[1],"428222728":[1],"4644055":[1],
	"13521798":[1,2],"512118299":[2],
	"394459713":[3],"40790144":[3],"34576085":[3],
	"428224937":[4],"361463458":[4],"8071889":[4],"13802847":[4,5],
	"364418569":[5],"1525670024":[],"330575908":[6],"6384927":[6],"4637345":[6],
	"386260892":[7],"1131496656":[7],
	"421921176":[8],"34575259":[8],"4744403":[8]
}

static func rise_at(p:Vector2,id:String,rise:float) -> float:
	if id=="40790144":
		# East Roanoke drops from 10th towards the frontage road.
		return (2.75+.085*(p.y+2244.707))*clampf((1230.198-p.x)/27.,0.,1.)
	if id=="8071889":
		var level := 1.75-.02*(p.x-1279.425)+.07*(p.y+2242.205)
		return maxf(0.,level*clampf((1305.-p.x)/19.,0.,1.))
	if id=="1525670024":
		# The SR 520 slip road stays below Delmar Drive East.
		return maxf(1.1,maxf(4.46-(p.x-1295.894)*.14,10.93-(1371.557-p.x)*.245))
	if id=="364418569":
		# Carry the driveway to its garage without dropping into the hill.
		return 3.97+(p.x-1300.1)*.062+(p.y+2226.2)*.058
	for index in JOINS.get(id,[]):
		var site:Array = SITES[index]
		var delta:Vector2 = p-site[0]
		var weight := clampf((site[4]-delta.length())/(site[4]-site[3]),0.,1.)
		if weight<=0.: continue
		var surface:float = maxf(0.,site[1]+delta.dot(site[2]))
		if index<2: surface = minf(5.65,surface)
		rise = lerpf(rise,surface,weight)
	return rise

# Preserve the mapped alley and move only the encroaching wall vertices
# of the adjacent inferred structures behind the pavement edge.
const ALLEYS := {
	"1304385556":"1441736231","676974741":"566149039",
	"217698064":"8111542","217698264":"512118299","217698280":"8111542",
	"217698896":"386260892","217698968":"386260891","217699042":"386260891",
	"217698915":"465283243"
}

static func wall(roads,id:String,p:Vector2) -> Vector2:
	var lane:Dictionary = roads.by_id.get(ALLEYS[id],{})
	if not lane: return p
	var closest := INF
	var foot := p
	for i in range(1,lane.points.size()):
		var near := Geometry2D.get_closest_point_to_segment(p,roads._v(lane.points[i-1]),roads._v(lane.points[i]))
		var dist := p.distance_to(near)
		if dist<closest:
			closest = dist
			foot = near
	return foot+foot.direction_to(p)*(lane.width*.5+.35) if closest<lane.width*.5+.35 else p


static func grade(p:Vector2,id:String) -> float:
	match id:
		"421921181": return maxf(0.,.25-p.distance_to(Vector2(12114,4715))*.038)
		"6405357": return maxf(0.,minf(1.,(4880.1-p.y)*.07))*(1.-smoothstep(12.,32.,absf(p.x-11950.)))
		"6346529": return maxf(0.,minf(1.,(p.x-1318.1)*.07))*(1.-smoothstep(12.,32.,absf(p.y+2246.8)))
	return 0.
