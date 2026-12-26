extends SceneTree

var failures := 0
var district
var labels := []
var landmarks := {
    "LUCKY": "538398081", "MONTANA": "810645183", "CITY BREW": "538398079",
    "MACKENZIE": "538398082", "FAIRBRIDGE": "810645179", "AUTOZONE": "810645195"
}

func _initialize():
    begin.call_deferred()

func check(condition: bool, text: String):
    print("OK " if condition else "FAIL ",text)
    failures += int(not condition)

func visible_from_approach(label: Label3D) -> bool:
    var target := label.global_position
    for i in 4:
        var pose: Transform3D = district.spawn(i)
        for d in range(15,181,5):
            var eye := pose.origin - pose.basis.z*d
            eye.y = district.elevation(eye.x,eye.z)+3
            var toward := eye.direction_to(target)
            if -pose.basis.z.dot(toward)<0.36: continue
            if -label.global_basis.z.dot(toward)<0.1 and not label.double_sided: continue
            if target.distance_to(eye)>175: continue
            var query := PhysicsRayQueryParameters3D.create(eye,target-toward*.2)
            if root.world_3d.direct_space_state.intersect_ray(query).is_empty(): return true
    return false

func lolo_sightlines():
    var seen := {}
    var guideposts := {}
    for frame in district.roads.find_children("Direction_*","Node3D",true,false):
        var captions := []
        for head in frame.find_children("*","Label3D",true,false):
            captions.append(head.text)
        guideposts[frame.name] = captions
    print("Direction signs ",guideposts)
    check(guideposts.size() >= 3 and str(guideposts).count("US 12 WEST")>=2,"junction direction signs on both US 93 approaches")
    var footprint_by_name := {}
    for building in district.data.buildings:
        var record: Dictionary = district.places.get(building.id,{})
        if record.get("name",""):
            footprint_by_name[record.name.to_upper()] = building.points
    var buried := []
    for label in labels:
        if not label.text in footprint_by_name: continue
        var polygon := PackedVector2Array()
        var origin := Vector2(label.global_position.x,label.global_position.z)
        for point in footprint_by_name[label.text]:
            polygon.append(Vector2(point[0],point[1])-origin)
        if Geometry2D.is_point_in_polygon(Vector2.ZERO,polygon):
            buried.append(label.text)
    print("Signs inside footprints ",buried.size()," ",buried.slice(0,8))
    var tokens := ["HAYLOFT","TRACTOR SUPPLY","FLORENCE COFFEE","NUTHOUSE","HAVOLINE"]
    for point in district.data.route:
        if point[1] < 8100 or point[1]>9350: continue
        var eye := Vector3(point[0],district.elevation(point[0],point[1])+2.8,point[1])
        for label in labels:
            var target: Vector3 = label.global_position
            if target.distance_to(eye)>150: continue
            for token in tokens:
                if token in seen or not token in label.text.to_upper(): continue
                var toward := eye.direction_to(target)
                if -label.global_basis.z.dot(toward)<0.1 and not label.double_sided: continue
                var q := PhysicsRayQueryParameters3D.create(eye,target-toward*.2)
                if root.world_3d.direct_space_state.intersect_ray(q).is_empty():
                    seen[token]=true
    print("Lolo road views ", seen.keys())
    check(seen.size()>=3,"Lolo commercial signs face highway")

func begin():
    district = load("res://missoula.gd").new()
    root.add_child(district)
    district.focus(Vector2.ZERO,true)
    await physics_frame
    await physics_frame
    var surfaces := {}
    var culled := 0
    var local_paint := 0
    for node in district.roads.get_children():
        if node is MeshInstance3D and node.material_override is ShaderMaterial:
            var mat: ShaderMaterial = node.material_override
            if not mat.shader.resource_path.ends_with("pavement.gdshader"): continue
            var layer = mat.get_shader_parameter("layer")
            var arrays = node.mesh.surface_get_arrays(0)
            if arrays[Mesh.ARRAY_TEX_UV]==null or (layer != 1 and arrays[Mesh.ARRAY_TEX_UV2]==null) or mat.get_shader_parameter("aggregate")==null:
                check(false,"missing pavement attributes")
                break
            surfaces[layer]=true
            if layer==1:
                var center: Vector3 = node.get_aabb().get_center()
                var available: float = node.visibility_range_end-node.visibility_range_end_margin
                for v in arrays[Mesh.ARRAY_VERTEX]:
                    if v.length()<35: local_paint+=1
                    if node.visibility_range_end and center.distance_to(v)>available:
                        print("Out of range paint ",node.name," vertex ",v," center ",center," max ",available)
                        culled+=1
                        break
    check(surfaces.size()==3,"three shader-backed layers with UV and texture data")
    check(culled==0 and local_paint>650,"local paint density and visibility, vertices %d, distant batches %d" % [local_paint,culled])
    var space = root.world_3d.direct_space_state
    var blocked := 0
    for x in range(-12,4):
        for z in range(-206,-187):
            var y = district.elevation(x,z)
            var hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x,y+4,z),Vector3(x,y-.2,z)))
            if not hit or hit.collider.get_meta("surface","")!="asphalt" or absf(hit.position.y-y)>.05:
                blocked += 1
    check(blocked==0,"304 unobstructed lane samples beneath Bitterroot Trail")
    var piers := 0
    for item in district.roads.get_children():
        if item is StaticBody3D and Vector2(item.position.x,item.position.z).distance_to(Vector2(-4.3,-196.47))<75:
            for col in item.get_children():
                if col is CollisionShape3D and col.shape is CylinderShape3D and col.shape.radius>.45: piers+=1
    check(piers>=2,"pedestrian bridge supports outside main road")
    var counts := [0,0]
    var kinds := {}
    var missing := 0
    for grove in district.find_children("Grove*","MultiMeshInstance3D",true,false):
        var far := int(grove.name.begins_with("GroveFar"))
        counts[far]+=grove.multimesh.instance_count
        if not far:
            kinds[grove.multimesh.mesh]=true
    var local := 0
    for pair in district.data.trees:
        var base := Vector2(pair[0],pair[1])
        if base.length()>350.0: continue
        local+=1
        var center := Vector3(base.x,district.elevation(base.x,base.y)+.6,base.y)
        var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(center+Vector3.RIGHT*.38,center))
        if not hit or not hit.collider.name.begins_with("Trunks"): missing+=1
    print("Local trees ",local)
    var resident:=0
    for tile in district.data.tiles:
        if not district.unbuilt.has(Vector2i(tile.x,tile.z)): resident+=tile.trees.size()
    check(counts[0]==resident and counts[0]==counts[1] and kinds.size()>=2,"two species with complete near and distant batches")
    check(local>0 and missing==0,"trunks near junction line up with data, misses %d" % missing)
    labels = district.find_children("*","Label3D",true,false)
    var matched := 0
    for token in landmarks:
        var footprint = district.data.buildings.filter(func(b):return b.id==landmarks[token])[0].points
        var nearby := 0
        var seen := 0
        for label in labels:
            var name_text: String = label.text.to_upper().replace("\n"," ")
            if not token in name_text: continue
            var xz := Vector2(label.global_position.x,label.global_position.z)
            if not footprint.any(func(pt):return xz.distance_to(Vector2(pt[0],pt[1]))<40): continue
            nearby+=1
            if visible_from_approach(label): seen+=1
        print(token," local signs ",nearby," visible from approaches ",seen)
        if seen: matched+=1
    check(matched>=4,"four or more recognizable landmark names with road sightlines")
    if "--lolo" in OS.get_cmdline_user_args():
        district.focus(Vector2(-3267,8864),true)
        await physics_frame
        await physics_frame
        labels=district.find_children("*","Label3D",true,false)
        lolo_sightlines()
    print("Visual fixture failures ", failures)
    quit(int(failures>0))
