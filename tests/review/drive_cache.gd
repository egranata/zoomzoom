extends "m310_ui.gd"
const Store=preload("res://trip_store.gd")
const HOME=Vector2i(2903,5981)
const ROOT="user://m3/"
var store
var gen
var length_tiles:=12

func fixture(x:int,version:="fixture"):
	var k:=HOME+Vector2i.RIGHT*x
	var heights:=[]
	heights.resize(4225)
	heights.fill(0.)
	var scene={"x":k.x,"y":k.y,"heights":heights,"roads":[[[0.,.5],[1.,.5],8.,"primary","Fixture",{},0]],"cover":[],"buildings":[],"year":0,"fallback":false,"version":version}
	var buf:=var_to_bytes({"scene":scene,"raw":{}}).compress(FileAccess.COMPRESSION_GZIP)
	var ctx:=HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(buf)
	var sha:=ctx.finish().hex_encode()
	var spec={"sha":sha,"size":buf.size()}
	FileAccess.open(ROOT+sha+".bin",FileAccess.WRITE).store_buffer(buf)
	FileAccess.open(ROOT+"world4_%d_%d_0.json"%[k.x,k.y],FileAccess.WRITE).store_string(JSON.stringify(spec))

func launch_fixture():
	DirAccess.make_dir_recursive_absolute(ROOT)
	fixture(0)
	game=preload("res://main.tscn").instantiate()
	root.add_child(game)
	for i in 3: await process_frame
	game.menu.options.photo=false
	game.menu.options.transfer=0
	var place={"label":"Test origin","lat":rad_to_deg(atan(sinh(PI*(1.-2.*(HOME.y+.5)/16384.)))),"lon":(HOME.x+.5)*360./16384.-180.}
	game.menu.start_place(place)
	gen=game.generator()
	for i in 10000:
		await process_frame
		if not paused: break
	check(game.live and not paused and gen.tiles.has(HOME),"fixture spawn")
	for i in 30: await physics_frame
	store=Store.new(gen.cache,false)
	menu=game.gps
	picker=menu.picker

func plan(x:int):
	var p:=Geo.unproject(gen.data.origin,Vector2(x+.5,.5)*gen.span)
	type_into(picker.latitude,str(p.lat))
	type_into(picker.longitude,str(p.lon))
	await click("Go")

func settle():
	var expiry:=Time.get_ticks_msec()+15000
	while (menu.preparing or menu.download or menu.worker) and Time.get_ticks_msec()<expiry: await process_frame
	check(not menu.preparing and not menu.worker and not menu.download,"worker stuck")
	print("Result ",menu.note.text," held ",menu.draft.protected.size()," tiles ",gen.tiles.size())

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/drive-cache-review"):
		quit(1)
		return
	await launch_fixture()
	for x in range(1,length_tiles+1):
		if x!=4: fixture(x)
	await key(KEY_G)
	await plan(length_tiles)
	check(menu.prepare.visible and menu.keys.size()==length_tiles,"whole drive not offered")
	await click("Prepare")
	await settle()
	check(menu.prepare.visible and menu.draft.protected.size()==4 and not menu.pending and not gen.preparing_drive,"gap accepted or lost progress")
	fixture(4,"incorrect")
	await click("Prepare")
	await settle()
	check(menu.prepare.visible and not menu.pending and menu.draft.protected.size()==4,"incompatible version accepted")
	fixture(4)
	await click("Prepare")
	await settle()
	check(menu.begin.visible and menu.pending and menu.pending.length>20000 and gen.tiles.size()<3,"long preview")
	check(menu.draft.protected.size()==length_tiles+1,"partial drive")
	check("13 scenery tiles cached" in menu.note.text,"wrong cache count in preview")
	await click("Navigate")
	var held=menu.drive
	check(not paused and Store.reservations.has(held.get_instance_id()),"drive reservations lost")
	var reverse:=preload("res://places/router.gd").new().solve(menu.route.points[-1],menu.position2(),held.roads.values())
	check(held.roads.has(HOME) and held.roads.size()==13 and reverse.get("length",0)>20000,"missing resident graph for reverse route")
	print("Reverse from retained roads ",reverse.get("length",0))
	var size:int=store._size(Store.reservations.get(held.get_instance_id(),{}))
	check(size>0 and not store.set_budget(size-1).ok,"undersized budget accepted")
	fixture(30)
	check(store.set_budget(size).ok and store._inventory().size()==length_tiles+1,"pressure did not evict unrelated object")
	for spec in held.protected.values():
		check(FileAccess.file_exists(ROOT+spec.sha+".bin"),"reserved object evicted")
	await key(KEY_G)
	await plan(length_tiles-2)
	menu.load_missing()
	menu.advance()
	check(menu.download!=null,"cancel test lacks worker")
	await key(KEY_ESCAPE)
	await settle()
	check(not gen.preparing_drive and not menu.panel.visible and Store.reservations.size()==1 and menu.drive==held,"cancel lost active drive or leaked reservation")
	await key(KEY_G)
	await click("Cancel")
	check(not Store.reservations and gen.attempts==0,"end navigation leaked reservations or fetched network")
	check(store.set_budget(1).ok and store._inventory().is_empty(),"released objects not evictable")
	check(store.set_budget(1048576).ok,"failed to reset disk budget")
	await key(KEY_G)
	await plan(1)
	print("Post eviction keys ",menu.keys)
	check(HOME in menu.keys,"mounted tile with evicted backing skipped")
	picker.online.button_pressed=true
	await plan(1)
	await click("Prepare")
	await settle()
	check(gen.attempts==0 and "Transfer limit" in menu.note.text,"zero transfer sent a request or wrong feedback")
	fixture(0)
	fixture(1)
	var saved:int=gen.settings.memory
	gen.settings.memory=100000
	await click("Prepare")
	await settle()
	check("memory" in menu.note.text and not menu.pending,"tiny memory budget accepted")
	gen.settings.memory=saved
	await click("Prepare")
	await settle()
	check(menu.pending and menu.draft.protected.size()==2,"recovery after limits")
	await click("Close")
	var link:=ROOT+"world4_2903_5981_0.json"
	FileAccess.open(link,FileAccess.WRITE).store_string('{"sha":false,"size":0}')
	await key(KEY_G)
	await plan(1)
	check(HOME in menu.keys,"malformed index trusted")
	print("Drive cache errors ",errors)
	quit(int(errors>0))
