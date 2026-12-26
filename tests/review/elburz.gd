# Independent wheel-track and clearance audit using pinned OSM approach points.
extends SceneTree

const SOUTH := Vector2(17858.609,-12900.268) # 137731291
const NORTH := Vector2(17858.752,-12998.037) # 138010513
const EXIT := Vector2(17841.166,-12901.123) # stop node 13981313758
const ENTRANCE := Vector2(17816.722,-12995.206)
const OVERPASSES := {"122554592":-12932.49,"122554578":-12965.94}
var district
var space: PhysicsDirectSpaceState3D
var failed := 0
var count := 0
var min_gap := INF
var max_step := 0.

func _initialize():
	run.call_deferred()

func check(ok: bool, msg: String):
	if not ok:
		if failed<10: printerr("FAIL ",msg)
		failed+=1

func top(p: Vector2, y: float, material: String) -> float:
	count+=1
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(p.x,y+1.1,p.y),Vector3(p.x,y-1.1,p.y)))
	check(not hit.is_empty() and hit.collider.get_meta("surface","")==material, "Expected %s at %s found %s" % [material,p,hit.get("collider")])
	return hit.position.y if hit else INF

func sample(a: Vector2,b: Vector2,material: String):
	var across := a.direction_to(b).orthogonal()
	var n := ceili(a.distance_to(b)*2.)
	var last := INF
	var box := BoxShape3D.new()
	box.size=Vector3(1.9,1.55,.55)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	for i in n+1:
		var p := a.lerp(b,float(i)/n)
		var y: float = district.elevation(p.x,p.y)
		check(district.available(p),"unavailable "+str(p))
		for wheel in [-.78,.78]:
			top(p+across*float(wheel),y,material)
		var h := top(p,y,material)
		if not is_finite(h): continue
		if is_finite(last): max_step=maxf(max_step,abs(h-last))
		last=h
		query.transform=Transform3D(Basis(Vector3.UP,atan2(across.y,-across.x)),Vector3(p.x,h+1.,p.y))
		check(space.intersect_shape(query,1).is_empty(),"body clearance "+str(p))

# Inspect actual visual surfaces. Collision rays alone cannot detect visual
# concrete across the lower carriageway because these walls are decorative.
func walls():
	var abutments := 0
	var sides := 0
	for item in district.roads.find_children("CurbAndLighting_*","MeshInstance3D",true,false):
		var arrays = item.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in range(0,vertices.size(),6):
			var a := vertices[i]
			if abs(a.x-SOUTH.x)>160 or abs(a.z+12950)>30: continue
			if colors[i].to_html(false)!="928a7a": continue
			var b := vertices[i+1]
			var foot := vertices[i+4]
			check(abs(foot.y-district.elevation(foot.x,foot.z)+.25)<.01,"buried wall foot")
			check(max(a.x,b.x)<SOUTH.x-4 or min(a.x,b.x)>NORTH.x+4,"lower passage remains open")
			if abs(a.z-b.z)>8:
				abutments+=1
				check(a.y-foot.y>4.5,"full height abutment")
			else: sides+=1
	print("Abutments ",abutments," approach panels ",sides)
	check(abutments==4 and sides>8,"both bridge ends and approaches")

func border(origin: Vector2i, fine: bool, x: float) -> Dictionary:
	var arrays = district.terrain_grid.build(origin,fine).surface_get_arrays(0)
	var edge := {}
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		if p.x==x: edge[p.z]=[p.y,arrays[Mesh.ARRAY_NORMAL][i]]
	return edge

func seams():
	for origin in [Vector2i(16000,-14400),Vector2i(-19200,12800),Vector2i(-1600,-1600)]:
		var left := border(origin,true,1600)
		var right := border(origin+Vector2i(1600,0),false,0)
		check(left.size()==41 and left==right,"fine/coarse border positions and normals "+str(origin))

func check_controls():
	var count_stops := 0
	var pack := "res://m3/elko/"
	var seen := {}
	for key in district.stream.manifest.bands:
		var chunk = JSON.parse_string(FileAccess.get_file_as_string(pack+key+".bin"))
		for road in chunk.roads:
			for node in road.get("stops",[]):
				if seen.has(node): continue
				seen[node]=true
				var i: int = road.nodes.find(node)
				var base := Vector2(road.points[i][0],road.points[i][1])
				var prev := Vector2(road.points[i-1][0],road.points[i-1][1])
				district.focus(base,true)
				for frame in 2: await physics_frame
				var signs = district.find_children("Stop_"+node,"Node3D",true,false)
				check(signs.size()==1,"missing or duplicated sign "+node)
				if signs.size()!=1: continue
				var sign_node: Node3D = signs[0]
				var relative := Vector2(sign_node.global_position.x,sign_node.global_position.z)-base
				var approach := prev.direction_to(base)
				check(approach.cross(relative)>road.width*.5+1.2,"post outside right shoulder "+node)
				var letters = sign_node.find_children("*","Label3D",true,false)
				check(letters.size()==1 and letters[0].text=="STOP","lettering "+node)
				if letters.size()==1:
					var front: Vector3 = letters[0].global_basis.z
					check(front.dot(Vector3(approach.x,0,approach.y))<-.999,"sign facing driver "+node)
				count_stops+=1
	check(count_stops==12,"expected twelve ramp signs")
	print("Distinct ramp signs ",count_stops)

func run():
	district=load("res://missoula.gd").new(true)
	root.add_child(district)
	space=root.world_3d.direct_space_state
	await physics_frame
	for pass_index in 2:
		district.focus(SOUTH,true)
		for i in 4: await physics_frame
		walls()
		sample(EXIT,SOUTH,"asphalt")
		sample(NORTH,ENTRANCE,"asphalt")
		for direction in [-1.,1.]:
			var lane := Vector2.RIGHT*float(direction)*1.55
			sample(SOUTH+lane,NORTH+lane,"asphalt")
		for id in OVERPASSES:
			for lane in [-1.55,1.55]:
				var p:=Vector2(17858.68+lane,OVERPASSES[id])
				var lower:=top(p,district.elevation(p.x,p.y),"asphalt")
				var upper:=top(p,district.roads.deck_height(p,id),"asphalt")
				min_gap=minf(min_gap,upper-lower)
		# Old Devils Gate Road, north beyond node 138010517.
		sample(Vector2(17861.15,-13081),Vector2(17858.651,-13108.555),"dirt")
		if pass_index==0:
			district.focus(Vector2(-37,47),true)
			for i in 4: await physics_frame
			check(not district.stream.active.has("4_-4"),"interchange was not evicted")
	seams()
	await check_controls()
	check(min_gap>=4.5 and min_gap<INF,"insufficient bridge gap")
	check(max_step<.15,"height discontinuity")
	print("Elburz rays ",count," minimum bridge separation ",min_gap," max step ",max_step," failures ",failed)
	quit(int(failed!=0))
