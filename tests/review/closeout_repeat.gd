extends "closeout_path.gd"

var digests:={}
var rays:={}
var builds:=[]
var activations:=[]
var count:=0

func rss():
	var proc=FileAccess.open("/proc/self/status",FileAccess.READ)
	while not proc.eof_reached():
		var text:=proc.get_line()
		if text.begins_with("VmRSS:"): return text.to_int()
	return 0

func digest(tile:Dictionary):
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var keys:Array=tile.meshes.keys()
	keys.sort()
	for name in keys:
		ctx.update(name.to_utf8_buffer())
		ctx.update(tile.meshes[name].get_faces().to_byte_array())
		if tile.shapes.has(name):
			ctx.update(tile.shapes[name].get_faces().to_byte_array())
	return ctx.finish().hex_encode()

func percentiles(values):
	values.sort()
	var results:=[]
	for f in [.5,.95,.99]:
		results.append(values[ceili(f*values.size())-1])
	return results

func run():
	if not Geo.offline():
		quit(1)
		return
	await launch()
	if not points: return
	var by_tile:={}
	var centers:={}
	for p in points:
		if gen.chart.installed(p): continue
		var key:Vector2i=gen.cell(p)
		var base:Vector2=gen.base(key)
		var end:Vector2=gen.base(key+Vector2i.ONE)
		var dist:=minf(minf(p.x-base.x,end.x-p.x),minf(p.y-base.y,end.y-p.y))
		if dist>centers.get(key,-1):
			centers[key]=dist
			by_tile[key]=p
	var section:=by_tile.keys().slice(-11)
	var reverse:=section.duplicate()
	reverse.reverse()
	print("Section ",section)
	var largest_tiles:=0
	var low:=0
	for lap in (10 if "--extended" in OS.get_cmdline_user_args() else 3):
		for key in section+reverse.slice(1):
			var p:Vector2=by_tile[key]
			await focus_at(p)
			if not gen.tiles.has(key):
				check(false,"unloaded "+str(key))
				continue
			var tile:Dictionary=gen.tiles[key]
			var result:String=digest(tile)
			if digests.has(key): check(result==digests[key],"geometry drift "+str(key))
			digests[key]=result
			largest_tiles=maxi(largest_tiles,gen.tiles.size())
			var offset:Vector3=game.car.map_origin
			query.from=Vector3(p.x-offset.x,1500,p.y-offset.z)
			query.to=Vector3(p.x-offset.x,-1200,p.y-offset.z)
			var hit:Dictionary=space.intersect_ray(query)
			check(not hit.is_empty(),"collision gap "+str(key))
			if hit:
				if rays.has(key): check(absf(rays[key]-hit.position.y)<.01,"reloaded height "+str(key))
				rays[key]=hit.position.y
			count+=1
		for i in 5: await process_frame
		low=rss()
		print("Roundtrip ",lap+1," loaded ",gen.tiles.size()," peak ",largest_tiles," runtime bytes ",gen.cost," static ",OS.get_static_memory_usage()," RSS KiB ",low," mounts ",mounts.size())
	for stat in gen.stats:
		builds.append(stat[3])
		activations.append(stat[4])
	check(digests.size()==11 and mounts.size()>=40 and gen.attempts+d.stream.attempts==0 and largest_tiles<10,"pressure, reload or offline")
	print("Repeat samples ",count," failures ",errors," recent mounts ",gen.stats.size()," p50/95/99 ms build ",percentiles(builds)," activation ",percentiles(activations))
	quit(int(errors>0))
