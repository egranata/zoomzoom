extends RefCounted

# The coarse and fine topologies share every border vertex, even when
# neighboring patches change detail independently.
const SIZE := 1600
const STEP := 40
const SIDE := 40
const SOURCE := "res://m3/terrain.bin"
const EXPECTED := "0e681c97718001134715010cd5e5c6bf4fc67304c59b19e57c2bf53ea85f0410"
var samples: PackedByteArray
var fallback: Dictionary
var bounds: Rect2i
var stride: int
var core: Rect2i
var city: Array
var fine := []
var coarse := []
var active := {}
var cuts := preload("res://cuttings.gd").new()

static func verified_samples(path: String, expected := EXPECTED) -> PackedByteArray:
	var file := FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<24 or file.get_length()>32000000: return PackedByteArray()
	var bytes := file.get_buffer(file.get_length())
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return bytes if ctx.finish().hex_encode()==expected else PackedByteArray()

static func valid() -> bool:
	return not verified_samples(SOURCE).is_empty()

func configure(grid: Dictionary,path := SOURCE, expected := EXPECTED) -> void:
	samples = verified_samples(path,expected)
	if samples.is_empty():
		# The original valley also includes a sparse, non-uniform horizon.
		fallback = grid
		bounds = Rect2i(-17600,-17600,35200,35200)
	else:
		var start := Vector2i(samples.decode_s32(4), samples.decode_s32(8))
		bounds = Rect2i(start, Vector2i(samples.decode_s32(12), samples.decode_s32(16))-start)
		stride = bounds.size.x / STEP + 1
	fine = topology(1)
	coarse = topology(4)
	if grid.is_empty(): return
	var b: Array = grid.bounds
	core = Rect2i(b[0],b[1],b[2]-b[0],b[3]-b[1])
	for z in range(grid.z0,grid.z0+core.size.y/STEP+1):
		city.append(PackedFloat64Array(grid.heights[z].slice(grid.x0,grid.x0+core.size.x/STEP+1)))

	_smooth_wye_cut()

func _smooth_wye_cut() -> void:
	# The original valley grid folds sharply across both I-90 carriageways
	# east of Wye. Filter the cut once, before terrain or road meshes exist.
	var center := Vector2i(-6000,-11920)
	if not core.encloses(Rect2i(center-Vector2i(360,360),Vector2i(720,720))): return
	var revised := {}
	for x in range(center.x-240,center.x+241,STEP):
		for z in range(center.y-240,center.y+241,STEP):
			var p := Vector2i(x,z)
			var weight := 1.-smoothstep(80.,240.,Vector2(p-center).length())
			if weight<=0: continue
			var total := 0.
			var kernel := [1,4,6,4,1]
			for i in 5:
				for j in 5:
					total += kernel[i]*kernel[j]*height(x+(i-2)*STEP,z+(j-2)*STEP)
			revised[p] = lerpf(height(x,z),total/256.,weight)
	for p in revised:
		city[(p.y-core.position.y)/STEP][(p.x-core.position.x)/STEP] = revised[p]

func height(x: int,z: int) -> float:
	if not city.is_empty() and x>=core.position.x and x<=core.end.x and z>=core.position.y and z<=core.end.y:
		return city[(z-core.position.y)/STEP][(x-core.position.x)/STEP]
	if samples.is_empty():
		var xs: Array = fallback.xs
		var zs: Array = fallback.zs
		var i := clampi(xs.bsearch(x)-1,0,xs.size()-2)
		var j := clampi(zs.bsearch(z)-1,0,zs.size()-2)
		var u := clampf(inverse_lerp(xs[i],xs[i+1],x),0,1)
		var v := clampf(inverse_lerp(zs[j],zs[j+1],z),0,1)
		var h: Array = fallback.heights
		return lerpf(lerpf(h[j][i],h[j][i+1],u),lerpf(h[j+1][i],h[j+1][i+1],u),v)
	var k := (z-bounds.position.y)/STEP*stride+(x-bounds.position.x)/STEP
	return samples.decode_u16(24+2*k)*.05-500.

func at(x: float,z: float) -> float:
	x = clampf(x,bounds.position.x,bounds.end.x)
	z = clampf(z,bounds.position.y,bounds.end.y)
	var a := mini(floori(x/STEP)*STEP,bounds.end.x-STEP)
	var b := mini(floori(z/STEP)*STEP,bounds.end.y-STEP)
	var u := (x-a)/STEP
	var v := (z-b)/STEP
	var nw := height(a,b)
	var se := height(a+STEP,b+STEP)
	if u>v:
		return nw*(1-u)+height(a+STEP,b)*(u-v)+se*v
	return nw*(1-v)+height(a,b+STEP)*(v-u)+se*u

func topology(skip: int) -> Array:
	var vertices := {}
	var indices := PackedInt32Array()
	var offsets := PackedVector2Array()
	for z in range(0,SIDE,skip):
		for x in range(0,SIDE,skip):
			var nw := Vector2i(x,z)
			var corners := [nw,nw+Vector2i(0,skip),nw+Vector2i(skip,skip),nw+Vector2i(skip,0)]
			var ring := []
			for i in 4:
				var a: Vector2i = corners[i]
				var b: Vector2i = corners[(i+1)%4]
				ring.append(a)
				if (a.x==b.x and a.x in [0,SIDE]) or (a.y==b.y and a.y in [0,SIDE]):
					for j in range(1,skip):
						ring.append(a+(b-a)*j/skip)
			var triangles := []
			if ring.size()==4:
				triangles = [ring[0],ring[1],ring[2],ring[2],ring[3],ring[0]]
			else:
				for j in ring.size():
					triangles.append_array([nw+Vector2i(skip/2,skip/2),ring[j],ring[(j+1)%ring.size()]])
			for p in triangles:
				if not vertices.has(p):
					vertices[p] = offsets.size()
					offsets.append(Vector2(p)*STEP)
				indices.append(vertices[p])
	return [offsets,indices]

func build(origin: Vector2i,detail: bool) -> ArrayMesh:
	var layout := fine if detail else coarse
	var offsets: PackedVector2Array = layout[0]
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	for p in offsets:
		var x := origin.x+int(p.x)
		var z := origin.y+int(p.y)
		var y := height(x,z)-.085
		vertices.append(Vector3(p.x,y,p.y))
		var tint := Color("939357").lerp(Color("45634c"),smoothstep(10,140,y))
		tint = tint.lerp(Color("aca075"),smoothstep(300,970,y))
		colors.append(tint.lerp(Color("eff4fd"),smoothstep(990,1530,y)))
		var dx := height(maxi(x-STEP,bounds.position.x),z)-height(mini(x+STEP,bounds.end.x),z)
		var dz := height(x,maxi(z-STEP,bounds.position.y))-height(x,mini(z+STEP,bounds.end.y))
		normals.append(Vector3(dx,2*STEP,dz).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_INDEX] = cuts.carve(self,origin,vertices,layout[1],colors,normals) if detail and not cuts.mouths.is_empty() else layout[1]
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func focus(parent: Node3D,pos: Vector2,ground: ShaderMaterial,bodies: Dictionary) -> void:
	var center := Vector2i((pos/SIZE).floor())
	var retained := {}
	for j in range(center.y-8,center.y+9):
		for i in range(center.x-8,center.x+9):
			var origin := Vector2i(i,j)*SIZE
			if not bounds.has_point(origin): continue
			var lo := Vector2(origin)
			var distance := pos.distance_to(pos.clamp(lo,lo+Vector2(SIZE,SIZE)))
			if distance>12000.: continue
			retained[origin] = true
			var patch: MeshInstance3D = active.get(origin)
			var solid := patch!=null and bodies.has(patch)
			var detail := distance < (1350. if solid else 850.)
			if patch and solid==detail: continue
			if not patch:
				patch = MeshInstance3D.new()
				patch.name = "Valley_%d_%d" % [i,j]
				patch.position = Vector3(origin.x,0,origin.y)
				patch.material_override = ground
				patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(patch)
				active[origin] = patch
			patch.mesh = build(origin,detail)
			if detail:
				var body := StaticBody3D.new()
				body.set_meta("surface","dirt")
				var shape := CollisionShape3D.new()
				var surface := patch.mesh.create_trimesh_shape()
				surface.backface_collision = true
				shape.shape = surface
				body.add_child(shape)
				patch.add_child(body)
				bodies[patch] = body
			elif solid:
				var old: StaticBody3D = bodies[patch]
				patch.remove_child(old)
				old.queue_free()
				bodies.erase(patch)
	for origin in active.keys():
		if retained.has(origin): continue
		var patch: MeshInstance3D = active[origin]
		bodies.erase(patch)
		parent.remove_child(patch)
		patch.queue_free()
		active.erase(origin)
