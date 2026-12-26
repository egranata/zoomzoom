extends SceneTree

const Pads = preload("res://forecourts.gd")
const Stream = preload("res://highway_stream.gd")
var failures := 0

func check(ok:bool,message:String):
	if not ok:
		printerr(message)
		failures += 1

func polygon(row:Dictionary,origin:Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	for v in row.points: result.append(Vector2(v[0],v[1])-origin)
	return result

func _initialize():
	var roofs := 0
	var stores := 0
	var traced := 0
	for nevada in [false,true]:
		var all := {}
		var catalog := Stream.catalog(nevada)
		var path := Stream.ELKO if nevada else Stream.ROOT
		for id in catalog.bands:
			var chunk:Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path+id+".bin"))
			for tile in chunk.tiles:
				for row in tile.buildings: all[row.id] = row
		if not nevada:
			for row in JSON.parse_string(FileAccess.get_file_as_string("res://city.json")).buildings: all[row.id] = row
		for row in all.values():
			if row.tags.get("amenity")!="fuel": continue
			if row.tags.get("building")!="roof":
				check(not Pads.APRONS.has(row.id),"paved store "+row.id)
				stores += 1
				continue
			roofs += 1
			if not Pads.APRONS.has(row.id): continue
			traced += 1
			var center := Vector2.ZERO
			for p in polygon(row,Vector2.ZERO): center += p
			center /= row.points.size()
			var pad := PackedVector2Array()
			for v in Pads.APRONS[row.id]: pad.append(Vector2(v[0],v[1]))
			check(not Geometry2D.triangulate_polygon(pad).is_empty(),"invalid pad "+row.id)
			for p in polygon(row,center):
				check(Geometry2D.is_point_in_polygon(p,pad),"roof outside pad "+row.id+" "+str(p))
			for other in all.values():
				if other.id==row.id: continue
				var p := Vector2(other.points[0][0],other.points[0][1])
				if center.distance_to(p)>300.: continue
				check(Geometry2D.intersect_polygons(pad,polygon(other,center)).is_empty(),"paved through "+other.id+" from "+row.id)
	print("Tagged roofs ",roofs," stores ",stores," traced ",traced," failures ",failures)
	quit(int(failures!=0 or roofs!=35 or stores!=3 or traced!=7))
