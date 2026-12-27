extends RefCounted

# The forecourt is a drivable surface only. Keep the source graph and its
# direction restrictions intact. Pump islands are visual, never barriers.
const ACCENT := Color("16857d")
const TRIM := Color("f3b348")
const PORCELAIN := Color("eeede5")
const DARK := Color("32414b")
var mesh

func populate(builder,scene:Dictionary):
	mesh = builder
	for station in scene.get("fuel",[]):
		if mesh.triangles>=mesh.limit: return
		station_pad(station,scene)

func station_pad(station:Dictionary,scene:Dictionary):
	var center:Vector2 = mesh.point(station.point)
	var a:Vector2 = mesh.point(station.lane[0])
	var b:Vector2 = mesh.point(station.lane[1])
	if a==b: return
	var nearest := Geometry2D.get_closest_point_to_segment(center,a,b)
	var axis := a.direction_to(b)
	var half := Vector2(5.,4.)
	var roof:PackedVector2Array = mesh.polygon(station.roof)
	if roof.size()==4:
		var u := roof[1]-roof[0]
		var v := roof[3]-roof[0]
		axis = (u if u.length_squared()>=v.length_squared() else v).normalized()
		center = (roof[0]+roof[1]+roof[2]+roof[3])*.25
		half = Vector2(maxf(u.length(),v.length()),minf(u.length(),v.length()))*.5
	elif nearest.distance_to(center)>7.: return
	mesh.cluster(center)
	var across := axis.orthogonal()
	# Include the nearby mapped driveway when possible. Shrink to the
	# footprint if the larger rectangle would overlap another structure.
	var near := nearest-center
	var delta := Vector2(near.dot(axis),near.dot(across))
	var pad := Rect2(-half,half*2.).grow(1.).expand(delta).grow(1.5)
	var mid := center+axis*pad.get_center().x+across*pad.get_center().y
	var pave := safe_pad(mid,axis,pad.size*.5,scene)
	if not pave:
		mid = center
		pad.size = half*2.
		pave = safe_pad(mid,axis,half,scene)
		# A neighbouring store can prevent a full-width apron but leave
		# a clear driveway between a canopy and a mapped service lane.
		if pave and near.length()>2.5:
			var path := near.normalized()
			var gap := Vector2(near.length()*.5,2.5)
			if safe_pad(center+near*.5,path,gap,scene):
				mesh.pavement("asphalt",center,nearest,path.orthogonal()*2.5,.061,Color("888981"))
	if pave:
		var length := axis*pad.size.x*.5
		mesh.pavement("asphalt",mid-length,mid+length,across*pad.size.y*.5,.068,Color("9d9b92"))
	elif roof.size()!=4: return
	# An obstructed lot can still have a mapped roof.
	for corner in roof:
		if not Rect2(Vector2.ZERO,mesh.extent).has_point(corner): return
		if mesh.chart and mesh.chart.installed(corner+mesh.tile_origin): return
	var top:float = mesh.height(center)+5.2
	for p in roof: top = maxf(top,mesh.height(p)+5.)
	if roof.size()==4:
		for i in 4:
			var r := Vector3(roof[i].x,top,roof[i].y)
			var s := Vector3(roof[i-1].x,top,roof[i-1].y)
			var h := Vector3(center.x,top,center.y)
			mesh.tri("detail",r,s,h,PORCELAIN)
			mesh.tri("detail",r+Vector3.UP*.65,h+Vector3.UP*.65,s+Vector3.UP*.65,Color("adb2b2"))
			mesh.quad("detail",r,s,s+Vector3.UP*.45,r+Vector3.UP*.45,ACCENT)
			mesh.quad("detail",r+Vector3.UP*.45,s+Vector3.UP*.45,s+Vector3.UP*.65,r+Vector3.UP*.65,TRIM)
	# Leave the center and each mapped lane open. Empty canopy corners
	# are preferable to putting columns or dispensers in moving traffic.
	var sites := []
	for side in [-1,1]:
		for end in [-1,1]:
			var pump:Vector2 = center+axis*(half.x-1.4)*end+across*(half.y-.95)*side
			# A driveway can cross the roof near one or both ends.
			# Try the space between driveways before omitting the island.
			if not clear_lane(pump,scene.roads):
				if roof.size()!=4 or half.x<6.: continue
				pump = center+axis*half.x*.42*end+across*(half.y-.95)*side
				if not clear_lane(pump,scene.roads): continue
			sites.append(pump)
	# Some stations have parallel lanes on both sides of a single island.
	# Search the gap for a pair of supports across the short axis.
	if roof.size()==4 and not sites and half.y>2.5:
		var offset := across*(half.y-1.4)
		for step in [0,-1,1,-2,2,-3,3,-4,4]:
			var midline:Vector2 = center+axis*step*.25
			if clear_lane(midline-offset,scene.roads) and clear_lane(midline+offset,scene.roads):
				sites = [midline-offset,midline+offset]
				break
	for pump in sites:
		var base:Vector3 = mesh.xyz(pump,.07)
		mesh.pumps[pump+mesh.tile_origin] = base.y
		if roof.size()==4:
			box(base,axis,.17,.17,top-base.y,PORCELAIN)
		box(base,axis,1.1,.52,.16,TRIM)
		box(base+Vector3.UP*.16,axis,.56,.34,.96,ACCENT)
		box(base+Vector3.UP*1.12,axis,.52,.33,.48,DARK)
		box(base+Vector3.UP*1.6,axis,.56,.34,.17,PORCELAIN)

func safe_pad(center:Vector2,axis:Vector2,half:Vector2,scene:Dictionary) -> bool:
	var x := axis*half.x
	var y := axis.orthogonal()*half.y
	var pad := PackedVector2Array([center+x+y,center-x+y,center-x-y,center+x-y])
	for corner in pad:
		if not Rect2(Vector2.ZERO,mesh.extent).has_point(corner): return false
		if mesh.chart and mesh.chart.installed(corner+mesh.tile_origin): return false
	var bounds := Rect2(center,Vector2.ZERO)
	for p in pad: bounds = bounds.expand(p)
	for line in scene.get("streams",[]):
		var a:Vector2 = mesh.point(line[0])
		var b:Vector2 = mesh.point(line[1])
		if bounds.intersects(Rect2(a,b-a).abs().grow(line[2]*.5),true): return false
	for row in scene.buildings:
		if row.size()>6 and row[6]=="canopy": continue
		var shape:PackedVector2Array = mesh.polygon(row[0])
		if shape.size()<3: continue
		var box2 := Rect2(shape[0],Vector2.ZERO)
		for p in shape: box2 = box2.expand(p)
		if bounds.intersects(box2,true) and Geometry2D.intersect_polygons(pad,shape): return false
	for row in scene.cover:
		if row[0]=="water" and Geometry2D.intersect_polygons(pad,mesh.polygon(row[1])): return false
	return true

func clear_lane(p:Vector2,roads:Array) -> bool:
	for row in roads:
		var near := Geometry2D.get_closest_point_to_segment(p,mesh.point(row[0]),mesh.point(row[1]))
		if p.distance_to(near)<float(row[2])*.5+1.3: return false
	return true

func box(base:Vector3,axis:Vector2,x:float,y:float,height:float,color:Color):
	var u := Vector3(axis.x,0,axis.y)*x
	var v := Vector3(axis.y,0,-axis.x)*y
	var up := Vector3.UP*height
	var corners := [base+u+v,base-u+v,base-u-v,base+u-v]
	for i in 4:
		mesh.quad("detail",corners[i],corners[i-1],corners[i-1]+up,corners[i]+up,color)
	mesh.quad("detail",corners[0]+up,corners[1]+up,corners[2]+up,corners[3]+up,color)
