extends "drive_cache.gd"

func response() -> PackedByteArray:
	var points:=[]
	for i in 13:
		var p:=Geo.unproject(gen.data.origin,Vector2(i+.5,.5)*gen.span)
		points.append([p.lon,p.lat])
	var steps:=[{"geometry":{"type":"LineString","coordinates":points.slice(0,7)},"name":"Meadow","maneuver":{"type":"depart"}},{"geometry":{"type":"LineString","coordinates":points.slice(6)},"name":"Hill","maneuver":{"type":"merge","modifier":"right"}}]
	return JSON.stringify({"code":"Ok","routes":[{"legs":[{"steps":steps}]}]},"",true,true).to_utf8_buffer()

func run():
	if not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/long-review"):
		quit(1)
		return
	var server:=TCPServer.new()
	if server.listen(0,"127.0.0.1")!=OK:
		quit(1)
		return
	OS.set_environment("ZOOMZOOM_OSRM","https://127.0.0.1:"+str(server.get_local_port()))
	await launch_fixture()
	await key(KEY_G)
	await plan(12)
	menu.lookup()
	check(not menu.find_route.visible and not menu.request and not server.is_connection_available(),"offline escaped")
	picker.online.button_pressed=true
	await plan(12)
	check(menu.find_route.visible and not server.is_connection_available() and not menu.request,"unsolicited route request")
	await click("RoadRoute")
	check(not menu.request and not server.is_connection_available() and gen.attempts==0,"zero transfer escaped")
	gen.settings.transfer=65536
	await click("RoadRoute")
	var deadline:=Time.get_ticks_msec()+2000
	while not server.is_connection_available() and Time.get_ticks_msec()<deadline: await process_frame
	check(server.is_connection_available() and menu.request!=null,"no explicit route request")
	var socket:=server.take_connection()
	var old=menu.request
	# A delayed reply must not take ownership after an edit.
	type_into(picker.latitude,"41")
	check(not menu.request and not menu.trip_path and not menu.prepare.visible,"request survived edit")
	menu.received(0,200,[],response(),old)
	check(not menu.request and not menu.trip_path and not menu.prepare.visible,"stale result won")
	print("Cancelled request attempts ",gen.attempts," transfer ",gen.transferred)
	check(gen.attempts==1,"confirmed provider request missing from counter")
	socket.disconnect_from_host()
	# Use an explicit loopback HTTPRequest to supply a known partial body.
	# This only exercises accounting. The real lookup above uses HTTPS.
	var partial:=HTTPRequest.new()
	menu.add_child(partial)
	menu.request=partial
	gen.preparing_drive=true
	var before:int=gen.settings.transfer
	check(partial.request("http://127.0.0.1:"+str(server.get_local_port())+"/fixture")==OK,"loopback start")
	deadline=Time.get_ticks_msec()+3000
	while not server.is_connection_available() and Time.get_ticks_msec()<deadline: await process_frame
	socket=server.take_connection()
	if socket:
		socket.put_data(("HTTP/1.1 200 OK\r\nContent-Length: 50000\r\n\r\n"+"x".repeat(20000)).to_utf8_buffer())
		while partial.get_downloaded_bytes()<1 and Time.get_ticks_msec()<deadline: await process_frame
		var bytes:=partial.get_downloaded_bytes()
		await key(KEY_ESCAPE)
		print("Partial bytes ",bytes," charged ",before-gen.settings.transfer)
		check(bytes>0 and before-gen.settings.transfer>=bytes and not gen.preparing_drive and not menu.request,"partial cancellation not charged")
		socket.disconnect_from_host()
		await key(KEY_G)
	else:
		check(false,"partial connection missing")
	server.stop()
	await plan(12)
	check(menu.find_route.visible and not menu.request,"missing retry offer")
	# Inject a valid payload at the completed-request boundary, without external traffic.
	var active:=HTTPRequest.new()
	menu.add_child(active)
	menu.request=active
	var payload:=response()
	var allowance:int=gen.settings.transfer
	menu.received(0,200,[],payload,active)
	check(menu.prepare.visible and not menu.begin.visible and not menu.preparing and menu.keys.size()==12,"route automatically started scenery or wrong corridor")
	check(gen.settings.transfer==allowance-payload.size(),"transfer accounting")
	await key(KEY_ESCAPE)
	check(not Store.reservations,"stale route reservation")
	for i in range(1,13): fixture(i)
	await key(KEY_G)
	picker.online.button_pressed=false
	await plan(12)
	check(menu.trip_path and menu.prepare.visible and menu.trip_credit.visible,"offline guide not reused")
	await click("Prepare")
	await settle()
	check(menu.pending and menu.begin.visible and menu.draft.protected.size()==13,"missing tile coverage")
	await click("Navigate")
	print("Guidance ",menu.guidance.text)
	check(not paused and "Merge right" in menu.guidance.text and not gen.settings.online,"lost explicit maneuver")
	await key(KEY_G)
	await click("Cancel")
	check(not menu.route and not Store.reservations and not menu.request,"cancellation leaked cache")
	print("Long GPS failures ",errors)
	quit(int(errors>0))
