extends "closeout_path.gd"

func fail_and_hold(p:Vector2):
	var key:Vector2i=gen.cell(p)
	var start:Vector3=game.car.map_position
	check(not game.guard_scenery(p),"missing cell accepted")
	check(not game.retry_scenery(),"immediate retry bypassed verification")
	var end:=Time.get_ticks_msec()+5000
	while not gen.failed.has(key) and Time.get_ticks_msec()<end: await process_frame
	print("Blocked ",key," ",gen.failed.get(key)," old cell ",gen.cell(menu.position2())," safe ",d.available(menu.position2()))
	check(gen.failed.has(key) and not gen.tiles.has(key),"failed job published")
	check(paused and d.available(menu.position2()) and start==game.car.map_position and game.blocked_at==p,"moved off verified surface")
	check("retry" in game.banner.text.to_lower() and "menu" in game.banner.text.to_lower(),"no recovery controls")

func run():
	if not Geo.offline() or not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/closeout-review"):
		quit(1)
		return
	await launch()
	if not points: return
	var p:Vector2=points[-1]
	var key:Vector2i=gen.cell(p)
	var link:="user://m3/world4_%d_%d_0.json"%[key.x,key.y]
	var original:=FileAccess.get_file_as_string(link)
	var meta=JSON.parse_string(original)
	var path:String="user://m3/"+meta.sha+".bin"
	var data:=FileAccess.get_file_as_bytes(path)
	await focus_at(Vector2(77152.05,-41885.14))
	var initial_revision:String=gen.settings.version
	check(not initial_revision.is_empty(),"no mounted revision")
	FileAccess.open(path,FileAccess.WRITE).store_buffer(data.slice(0,data.size()/2))
	await fail_and_hold(p)
	FileAccess.open(path,FileAccess.WRITE).store_buffer(data)
	var bundle=bytes_to_var(data.decompress_dynamic(32000000,FileAccess.COMPRESSION_GZIP))
	bundle.scene.version="unrelated"
	var changed:=var_to_bytes(bundle).compress(FileAccess.COMPRESSION_GZIP)
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(changed)
	var sha:=ctx.finish().hex_encode()
	FileAccess.open("user://m3/"+sha+".bin",FileAccess.WRITE).store_buffer(changed)
	FileAccess.open(link,FileAccess.WRITE).store_string(JSON.stringify({"sha":sha,"size":changed.size()}))
	await fail_and_hold(p)
	FileAccess.open(link,FileAccess.WRITE).store_string(original)
	check(not game.retry_scenery(),"unexpected immediate retry")
	var end:=Time.get_ticks_msec()+5000
	while not gen.available(p) and Time.get_ticks_msec()<end: await process_frame
	check(game.retry_scenery() and gen.available(p) and gen.settings.version==initial_revision and gen.attempts+d.stream.attempts==0,"repair not available or mixed revision")
	print("Recovered ",key," revision ",gen.settings.version," failures ",errors)
	quit(int(errors>0))
