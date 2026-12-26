extends RefCounted

# Estimated longitudinal profiles in Seattle chart metres. Use the same
# height field for branches that meet below grade, including merge tapers.
static func floor_y(site:String, p:Vector2, ground:float) -> float:
	var x := p.x
	var z := p.y
	match site:
		"aurora":
			var target := maxf(-8.,maxf(22.1-(z-89.)*.079,4.35-(3280.-z)*.079))
			return lerpf(ground,target,smoothstep(0.,26.,minf(z-89.,3280.-z)))
		"island":
			var target := lerpf(28.8,22.25,(x-6446.)/804.)
			return lerpf(ground,target,smoothstep(0.,35.,minf(x-6446.,7244.-x)))
		"baker":
			var target := maxf(36.,maxf(43.6-(x-2517.)*.061,41.5-(3564.-x)*.061))
			if x>3460.:
				return lerpf(36.,41.8,clampf((x-3460.)/103.,0.,1.))
			return lerpf(ground,target,smoothstep(0.,25.,x-2517.))
		"crest":
			return ground+.08*smoothstep(0.,10.,minf(x-8104.,8199.-x))
		"arch":
			return ground+.588*smoothstep(1365.,1385.,z)-7.4*smoothstep(3.,108.,minf(z-1100.,1335.-z))
		"seneca":
			return ground-7.4*smoothstep(0.,98.,minf(z-1503.,1709.-z))
	return ground

# Cut the high-resolution terrain only at the portal transitions. In the
# deep interior the undisturbed surface remains above the tunnel roof.
var mouths := {}
func configure(rows:Array):
	for row in rows:
		var points:Array = row[2]
		for i in range(1,points.size()):
			var a := Vector2(points[i-1][0],points[i-1][1])
			var b := Vector2(points[i][0],points[i][1])
			var side := a.direction_to(b).orthogonal()*(float(row[1])*.5+.75)
			var ribbon := PackedVector2Array([a-side,b-side,b+side,a+side])
			var bounds := Rect2(a,b-a).abs().grow(side.length())
			var lo := Vector2i((bounds.position/40.).floor())
			var hi := Vector2i((bounds.end/40.).floor())
			for x in range(lo.x,hi.x+1):
				for z in range(lo.y,hi.y+1):
					var key := Vector2i(x,z)
					if not mouths.has(key): mouths[key]=[]
					mouths[key].append([row[0],ribbon])

func carve(grid,origin:Vector2i,vertices:PackedVector3Array,indices:PackedInt32Array,colors:PackedColorArray,normals:PackedVector3Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in range(0,indices.size(),3):
		var v := vertices[indices[i]]
		var p := Vector2(v.x,v.z)+Vector2(origin)
		if i % 6 == 3: p -= Vector2(40,40)
		var key := Vector2i((p/40.).floor())
		var parts := []
		for cut in mouths.get(key,[]):
			var clip:PackedVector2Array = cut[1]
			var center := Geometry2D.get_closest_point_to_segment(p+Vector2(20,20),(clip[0]+clip[3])*.5,(clip[1]+clip[2])*.5)
			var ground:float = grid.at(center.x,center.y)
			if ground-floor_y(cut[0],center,ground)>11.: continue
			if parts.is_empty():
				var triangle := PackedVector2Array()
				for j in 3:
					var q := vertices[indices[i+j]]
					triangle.append(Vector2(q.x,q.z)+Vector2(origin))
				parts.append(triangle)
			var remain := []
			for part in parts:
				remain.append_array(Geometry2D.clip_polygons(part,clip))
			parts=remain
			if parts.is_empty():
				parts=[PackedVector2Array()]
				break
		if parts.is_empty():
			for j in 3: out.append(indices[i+j])
			continue
		for part in parts:
			if part.size()<3: continue
			var start := vertices.size()
			for q in part:
				vertices.append(Vector3(q.x-origin.x,grid.at(q.x,q.y)-.085,q.y-origin.y))
				colors.append(colors[indices[i]])
				normals.append(normals[indices[i]])
			var ids := Geometry2D.triangulate_polygon(part)
			for j in range(0,ids.size(),3):
				out.append(start+ids[j])
				out.append(start+ids[j+2])
				out.append(start+ids[j+1])
	return out
