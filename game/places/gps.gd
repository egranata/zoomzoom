extends "res://places/ui.gd"

const Geo = preload("res://places/geo.gd")
const Router = preload("res://places/router.gd")
var game
var panel := ColorRect.new()
var picker = preload("res://places/picker.gd").new()
var preview := preload("res://places/preview_map.gd").new()
var local_roads := PackedVector2Array()
var queued_pin := {}
var cursor_label:Label
var note:Label
var guidance := preload("res://places/guidance.gd").new()
var begin:Button
var save:Button
var cancel:Button
var launch:Button
var prepare:Button
var destination := {}
var candidate := {}
var route := {}
var pending := {}
var worker:Thread
var job
var discarded := false
var recalculating := false
var preparing := false
var cursor := 0
var last_attempt := Vector2.INF
const Estimate = preload("res://traffic/eta.gd")
var eta_seconds := 0.
var next_eta := 0
var remaining := 0.
var reroutes := 0
var next_fix := 0
var missed := 0
var keys := []
const DriveCache = preload("res://places/drive_cache.gd")
var drive = DriveCache.new()
var draft = DriveCache.new()
var download:Thread
var completed := 0
var wider := false
var fallback_cells := []
var checked_route := {}
var planning_bounds:Rect2
const Highway = preload("res://places/highway.gd")
var highway
var request:HTTPRequest
var find_route:Button
var vectors := CheckBox.new()
var trip_credit:Label
var max_response := 0
var trip_path := {}

func setup(host):
	game = host
	layer = 3
	process_mode = Node.PROCESS_MODE_ALWAYS
	launch = button(self,"GPS","Set GPS   "+game.key_title("G"),Vector2(26,303),Vector2(134,44))
	launch.focus_mode = Control.FOCUS_NONE
	launch.pressed.connect(open)
	guidance.position = Vector2(450,20)
	guidance.hide()
	add_child(guidance)
	panel.color = Color("081725fa")
	panel.size = Vector2(1280,720)
	add_child(panel)
	panel.hide()
	label(panel,"Set GPS destination",Vector2(61,60),34,Color.WHITE)
	panel.add_child(picker)
	picker.position = Vector2(62,145)
	picker.setup(self,"Preview route",game.travel.get("online",false))
	if not game.generator() and game.district.stream.pinned_only:
		picker.online.button_pressed = false
		picker.online.disabled = true
	picker.chosen.connect(plan)
	picker.edited.connect(invalidate)
	preview.position = Vector2(668,82)
	preview.size = Vector2(548,391)
	preview.clip_contents = true
	panel.add_child(preview)
	preview.picked.connect(pick_destination)
	label(panel,"Click a road to preview a destination",Vector2(668,44),16,Color("adc4cc"))
	cursor_label = label(panel,"",Vector2(960,44),16,Color("80f1c0"))
	cursor_label.size = Vector2(256,25)
	cursor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	preview.mouse_exited.connect(func(): cursor_label.text = "")
	note = label(panel,"",Vector2(668,486),18,Color("b3dde5"))
	note.size = Vector2(548,95)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	begin = button(panel,"Navigate","Start navigation",Vector2(668,598),Vector2(258,54))
	begin.add_theme_stylebox_override("normal",style(Color("146959")))
	begin.pressed.connect(accept)
	save = button(panel,"SaveTrip","Save trip",Vector2(331,598),Vector2(258,54))
	save.pressed.connect(save_trip)
	prepare = button(panel,"Prepare","Prepare full drive",begin.position,begin.size)
	prepare.pressed.connect(load_missing)
	find_route = button(panel,"RoadRoute","Find road route",begin.position,begin.size)
	find_route.pressed.connect(lookup)
	vectors.text = "Use vector scenery for this trip to reduce downloads"
	vectors.position = Vector2(61,551)
	panel.add_child(vectors)
	vectors.toggled.connect(func(_v): refresh_offer())
	trip_credit = label(panel,"Routing by OSRM · © OpenStreetMap contributors",Vector2(668,662),14,Color("b3dde5"))
	find_route.hide()
	vectors.hide()
	vectors.disabled = false
	trip_credit.hide()
	cancel = button(panel,"Cancel","End navigation",Vector2(62,598),Vector2(249,54))
	cancel.pressed.connect(stop)
	button(panel,"Close","Back to drive    Esc",Vector2(949,598),Vector2(267,54)).pressed.connect(close)

func position2() -> Vector2:
	return Vector2(game.car.map_position.x,game.car.map_position.z)

func open():
	if get_tree().paused or not game.running: return
	get_tree().paused = true
	game.pressed = ""
	game.recovery = 0
	panel.show()
	game.update_hints()
	cancel.visible = not destination.is_empty()
	begin.hide()
	save.hide()
	prepare.hide()
	pending = {}
	candidate = {}
	if worker: discarded = true
	note.text = "Choose a destination to preview the drive." if not destination else "Navigating to "+destination.label
	local_roads = loaded_roads()
	refresh_map()
	if picker.by_position.button_pressed: picker.latitude.grab_focus()
	else: picker.address.grab_focus()

func abandon():
	if request:
		account_lookup(request.get_downloaded_bytes())
		request.cancel_request()
		request.queue_free()
		request = null
	highway = null
	find_route.hide()
	vectors.hide()
	vectors.disabled = false
	trip_credit.hide()
	trip_path = {}
	preparing = false
	if download:
		draft.current.cancel()
	else:
		draft.release()
		if game.generator(): game.generator().preparing_drive = false
	checked_route = {}
	keys = []
	wider = false
	fallback_cells.clear()

func invalidate():
	queued_pin = {}
	if worker: discarded = true
	abandon()
	pending = {}
	candidate = {}
	begin.hide()
	save.hide()
	prepare.hide()
	note.text = "Choose a destination to preview the drive."
	refresh_map(false)

func close():
	if not panel.visible: return
	if worker: discarded = true
	picker.clear_result()
	panel.hide()
	local_roads.clear()
	get_tree().paused = false
	game.pressed = ""
	game.previous = ""
	game.update_hints()

func clear():
	eta_seconds = 0.
	drive.release()
	route = {}
	destination = {}
	game.street_map.route = PackedVector2Array()
	game.street_map.ink.queue_redraw()
	if game.generator(): game.generator().route = PackedVector2Array()
	launch.text = "Set GPS   "+game.key_title("G")

func stop():
	clear()
	guidance.hide()
	close()

func corridor(start:Vector2,end:Vector2) -> Dictionary:
	var stream = game.district.stream
	var bands := {}
	# A straight corridor between shores can miss the entire SR 520
	# crossing. Include the approaches without loading the whole city.
	var detour := PackedVector2Array()
	if stream.city and minf(start.x,end.x)<6100. and maxf(start.x,end.x)>6100.:
		var west := start if start.x<end.x else end
		var east := end if start.x<end.x else start
		detour = PackedVector2Array([west,Vector2(1600,west.y),Vector2(1150,-2150),
			Vector2(10800,-2120),Vector2(11100,east.y)])
		if east.y>3500. and east.x<10500.:
			# Mercer Island can reach the crossing via the East Channel.
			detour.append_array(PackedVector2Array([Vector2(11980,4320),Vector2(10500,4810)]))
		detour.append(east)
	for id in stream.manifest.bands:
		if stream.active.has(id) or (stream.pinned_only and not stream.allowed.has(id)): continue
		# Include all of Elko. The next interchange on eastbound I-80 can
		# be several kilometres beyond a westbound destination.
		if stream.city:
			var box:Rect2 = stream.boxes[id]
			var center := box.get_center()
			var margin := box.size.length()*.5+950.
			var near := center.distance_to(Geometry2D.get_closest_point_to_segment(center,start,end))<=margin
			for i in range(1,detour.size()):
				if center.distance_to(Geometry2D.get_closest_point_to_segment(center,detour[i-1],detour[i]))<=margin:
					near = true
					break
			if not near: continue
		elif not stream.grid:
			var y := float(id)*float(stream.manifest.span)
			if y>maxf(start.y,end.y)+950. or y+stream.manifest.span<minf(start.y,end.y)-950.: continue
		bands[id] = stream.manifest.bands[id]
	return {"stream":stream,"bands":bands,"root":stream.source_root,"offline":stream.offline or stream.pinned_only or stream.origin_port!=0}

func plan(place:Dictionary,reroute:=false):
	if worker or preparing or download or request:
		note.text = "Finishing the previous request. Please try again in a moment."
		return
	if not Geo.valid(place): return
	discarded = false
	recalculating = reroute
	if not reroute: abandon()
	begin.hide()
	save.hide()
	prepare.hide()
	pending = {}
	candidate = place
	if not reroute: refresh_map()
	var start := position2()
	var end := Geo.project(game.district.data.origin,place)
	var gen = game.generator()
	var frame = gen.chart if gen else null
	planning_bounds = game.driving_bounds()
	if not planning_bounds.has_point(end):
		if reroute: guidance.status("Outside GPS coverage · Change destination")
		note.text = "Outside this drive’s scenery coverage. Start a new drive closer to this destination."
		return
	if gen and not reroute and not (frame and frame.installed(start) and frame.installed(end)):
		if start.distance_to(end)>20000.:
			highway = Highway.new(game.district.data.origin,start,place)
			var cached:Dictionary = highway.cached(gen.cache)
			if cached:
				show_trip(cached)
				return
			var key:Vector2i = gen.cell(end)
			var index := "user://m3/world4_%d_%d_%d.json"%[key.x,key.y,int(gen.settings.photo)]
			if (Geo.offline() or not picker.online.button_pressed) and FileAccess.file_exists(index):
				highway = null
				if not offer(DriveCache.corridor(gen,PackedVector2Array([start,end]))): calculate(false)
				return
			if picker.online.button_pressed and not Geo.offline():
				note.text = "Outside local road coverage. Find road route sends both coordinates to the OSRM routing service. Scenery downloads are confirmed separately."
				find_route.show()
			else: note.text = "Outside cached road coverage. Enable online lookup and preview again to find a road route."
			return
		if offer(DriveCache.corridor(gen,PackedVector2Array([start,end]))): return
	calculate(reroute)

func lookup():
	if not highway or request or Geo.offline() or not picker.online.button_pressed: return
	var gen = game.generator()
	if gen.thread:
		note.text = "Waiting for the current scenery download. Try again in a moment."
		return
	if Time.get_ticks_msec()-Highway.last_request<1100:
		note.text = "Wait a moment before requesting another route."
		return
	max_response = mini(Highway.LIMIT,gen.settings.transfer)
	if max_response<1:
		note.text = "Transfer limit reached. Increase the trip allowance in Settings."
		return
	Highway.last_request = Time.get_ticks_msec()
	request = HTTPRequest.new()
	add_child(request)
	request.use_threads = true
	request.max_redirects = 0
	request.body_size_limit = max_response
	request.request_completed.connect(received.bind(request))
	note.text = "Finding a road route…"
	find_route.hide()
	if not highway.url.begins_with("https://") or request.request(highway.url,["User-Agent: ZoomZoom/3.10 (+https://github.com/egranata/zoomzoom)"])!=OK:
		received(-1,0,[],PackedByteArray(),request)
		return
	gen.attempts += 1
	gen.preparing_drive = true
	var active := request
	var deadline := Time.get_ticks_msec()+25000
	while request==active and Time.get_ticks_msec()<deadline: await get_tree().process_frame
	if request==active:
		received(-1,0,[],PackedByteArray(),active)

func account_lookup(used:int):
	var gen = game.generator()
	gen.preparing_drive = false
	gen.transferred += used
	gen.settings.transfer = maxi(0,gen.settings.transfer-used)

func received(status:int,code:int,_headers,body:PackedByteArray,active:HTTPRequest):
	if request!=active: return
	var used := maxi(body.size(),active.get_downloaded_bytes())
	account_lookup(max_response if status==HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED else used)
	if status<0: active.cancel_request()
	request.queue_free()
	request = null
	var gen = game.generator()
	var result:Dictionary = highway.parse(body) if status==HTTPRequest.RESULT_SUCCESS and code==200 else {}
	if not result:
		note.text = "No usable road route returned. Check connectivity and try another road near your destination."
		find_route.show()
		return
	if not highway.save(gen.cache,body):
		note.text = "Cannot cache this route. Check the disk limit in Settings."
		find_route.show()
		return
	show_trip(result)

func show_trip(result:Dictionary):
	trip_path = result
	trip_credit.show()
	vectors.set_pressed_no_signal(true)
	vectors.visible = game.generator().settings.photo
	refresh_offer()

func refresh_offer():
	if not trip_path or preparing: return
	begin.hide()
	save.hide()
	pending = {}
	var gen = game.generator()
	draft.release()
	if not Highway.Store.reserve(draft.get_instance_id(),highway.spec,gen.cache,highway.link):
		note.text = "Route evicted. Preview again."
		return
	draft.photo = gen.settings.photo and not vectors.button_pressed
	checked_route = trip_path
	refresh_map()
	if offer(DriveCache.corridor(gen,trip_path.points)):
		note.text = distance(trip_path.length)+" via OSRM · "+note.text
	else: finish_plan(trip_path)

func offer(cells:Array) -> bool:
	var gen = game.generator()
	keys = []
	for key in cells:
		if draft.protected.has(key): continue
		if (draft.photo==null or draft.photo==gen.settings.photo) and gen.tiles.has(key) and draft.retain(gen,key,gen.tiles[key].get("object",{})):
			draft.roads[key] = gen.tiles[key].roads
			continue
		keys.append(key)
	if keys.is_empty(): return false
	var allowance:float = gen.settings.transfer/1048576.
	note.text = "%d tiles to check  ·  %.1f MiB transfer left\nAllow roughly 1–6 MiB per uncached tile. Cached tiles are reused."%[keys.size(),allowance]
	prepare.text = "Prepare full drive" if picker.online.button_pressed else "Check cached drive"
	prepare.show()
	return true

func calculate(reroute:bool):
	var start := position2()
	var d = game.district
	var end := Geo.project(d.data.origin,candidate)
	var gen = game.generator()
	var frame = gen.chart if gen else null
	var groups := [d.data.roads]
	for pack in d.stream.active.values(): groups.append(pack.roads)
	if gen:
		var remote:Dictionary = drive.roads if reroute else draft.roads
		for tile in gen.tiles.values(): groups.append(tile.roads)
		for key in remote:
			if not gen.tiles.has(key): groups.append(remote[key])
	var source := {} if game.live else corridor(start,end)
	last_attempt = start
	discarded = false
	recalculating = reroute
	if reroute: guidance.status("Recalculating…")
	note.text = "Finding a driving route…"
	worker = Thread.new()
	job = Router.new()
	if worker.start(job.plan.bind(start,end,groups,d.data.get("restrictions",[]),frame,source))!=OK:
		worker = null
		note.text = "Could not start the route calculation."

func load_missing():
	var gen = game.generator()
	if not gen or not keys or download or preparing: return
	vectors.disabled = true
	gen.preparing_drive = true
	completed = 0
	preparing = true
	prepare.hide()
	note.text = "Waiting for the current scenery request…"

func failed(message:String):
	preparing = false
	game.generator().preparing_drive = false
	note.text = message+". Check settings or retry. Finished tiles stay cached."
	prepare.show()
	prepare.text = "Retry preparation"

func advance():
	var gen = game.generator()
	if download:
		if download.is_alive(): return
		var tile:Dictionary = download.wait_to_finish()
		download = null
		draft.account(gen)
		if not preparing:
			abandon()
			return
		var error:String = draft.add(gen,keys[completed],tile)
		if error:
			failed(error)
			return
		completed += 1
	if not preparing or gen.thread: return
	while completed<keys.size() and draft.protected.has(keys[completed]): completed += 1
	if completed==keys.size():
		preparing = false
		gen.preparing_drive = false
		if checked_route:
			var result := checked_route
			checked_route = {}
			finish_plan(result)
		else: calculate(false)
		return
	var key:Vector2i = keys[completed]
	note.text = "Preparing tile %d of %d   ·   %.1f MiB left\nEsc cancels preparation and keeps cached tiles."%[completed+1,keys.size(),gen.settings.transfer/1048576.]
	download = Thread.new()
	if download.start(draft.start(gen,key,picker.online.button_pressed and not Geo.offline()))!=OK:
		download = null
		failed("Cannot start scenery worker")

func finish_plan(result:Dictionary):
	if discarded: return
	if result.has("error"):
		note.text = result.error
		var gen = game.generator()
		if not recalculating and gen and not wider and draft.protected:
			if not fallback_cells:
				for key in draft.protected:
					for x in range(-1,2):
						for y in range(-1,2):
							var other:Vector2i = key+Vector2i(x,y)
							if other not in fallback_cells and (not gen.chart or gen.chart.needed(other,gen.base(other),gen.span*1.1)):
								fallback_cells.append(other)
				# A local detour across a tile corner often needs only two
				# neighbors. Keep the original ring for a second attempt.
				var end := Geo.project(game.district.data.origin,candidate)
				if not gen.chart and draft.protected.size()==1 and last_attempt.distance_to(end)<gen.span*.5:
					var local := DriveCache.corridor(gen,PackedVector2Array([last_attempt,end]),minf(550.,gen.span*.35))
					if offer(local):
						prepare.text = "Check nearby roads"
						note.text = "A detour may use nearby roads. "+note.text
						return
			wider = true
			if offer(fallback_cells):
				prepare.text = "Try wider route"
				note.text = "No connection yet. "+note.text
		if recalculating:
			guidance.status("Off route · No route from here\nContinue to a mapped road or change GPS")
			if game.generator(): game.generator().route = PackedVector2Array()
			game.street_map.route = PackedVector2Array()
			game.street_map.ink.queue_redraw()
		return
	if not recalculating and game.generator():
		for point in result.points:
			if not planning_bounds.has_point(point):
				note.text = "This route leaves the drive’s scenery coverage."
				return
		if offer(DriveCache.corridor(game.generator(),result.points)):
			checked_route = result
			return
	pending = result
	if recalculating:
		reroutes += 1
		accept()
		return
	var duration := Estimate.estimate(result,0,result.points[0],game.traffic)
	note.text = "%s\n%s drive  ·  %s  ·  %s from destination"%[str(candidate.label).left(44),distance(result.length),Estimate.arrival(duration),distance(result.snap)]
	if draft.protected:
		note.text += "\nDrive ready · %d scenery tiles cached"%draft.protected.size()
	begin.show()
	save.disabled = false
	save.show()
	refresh_map()

func save_trip():
	if not panel.visible or not pending or save.disabled: return
	var source = game.generator().cache if game.live else game.district.stream
	var store = preload("res://places/saved_trips.gd").new(source,not game.live)
	var result:Dictionary = store.capture(self)
	note.text = result.message
	save.disabled = result.ok

func restore(trip:Dictionary):
	if trip.get("free_drive",false): return
	drive.roads = trip.get("graph",{})
	candidate = trip.destination
	pending = trip.route
	accept(trip.get("cursor",0))

func accept(index:=0):
	if not pending: return
	destination = candidate
	route = pending
	route.erase("roads")
	pending = {}
	cursor = index
	missed = 0
	remaining = route.length
	next_eta = 0
	game.street_map.visible = true
	guidance.show()
	launch.text = "GPS   "+game.key_title("G")
	if panel.visible:
		drive.release()
		drive = draft
		if drive.photo!=null:
			game.generator().settings.photo = drive.photo
			game.generator().failed.clear()
		draft = DriveCache.new()
		if game.generator(): game.generator().settings.online = picker.online.button_pressed and not Geo.offline()
		Geo.remember(destination,"recent")
		close()
	update(position2())

func distance(m:float) -> String:
	return "%.1f mi"%(m/1609.344) if m>300 else "%d ft"%roundi(m*3.28084)

func update(p:Vector2):
	if not route: return
	var line:PackedVector2Array = route.points
	var nearest := INF
	var point := p
	var index := cursor
	for i in range(maxi(0,cursor-1),mini(cursor+20,line.size()-1)):
		var q := Geometry2D.get_closest_point_to_segment(p,line[i],line[i+1])
		var gap := p.distance_to(q)
		if gap>=nearest: continue
		nearest = gap
		point = q
		index = i
	if line.size()==1 or (p.distance_to(line[-1])<13 and index>=line.size()-3):
		clear()
		guidance.status("Arrived at destination")
		remaining = 0
		return
	if nearest>24:
		missed += 1
		if missed>=3 and not worker and p.distance_to(last_attempt)>15: plan(destination,true)
		return
	cursor = index
	missed = 0
	var path := line.slice(index)
	path[0] = point
	game.street_map.route = path
	game.street_map.ink.queue_redraw()
	if game.generator(): game.generator().route = path
	var instruction := ""
	var next := 0.
	remaining = 0.
	for i in range(index+1,line.size()):
		remaining += line[i].distance_to(point if i==index+1 else line[i-1])
		if instruction or i==line.size()-1 or remaining<2: continue
		if route.has("turns"):
			if route.turns.has(i):
				instruction = route.turns[i]
				next = remaining
			continue
		var angle := line[i-1].direction_to(line[i]).angle_to(line[i].direction_to(line[i+1]))
		if absf(angle)<.58: continue
		var turn := "Turn right" if angle>0 else "Turn left"
		if absf(angle)>2.65: turn = "Make a U-turn"
		instruction = turn+" onto "+str(route.names[i]).left(70)
		next = remaining
	if not instruction:
		instruction = "Continue to destination"
		next = remaining
	var heading := -Vector2(game.car.basis.z.x,game.car.basis.z.z)
	if heading.dot(line[index].direction_to(line[index+1]))<-.6:
		instruction = "Turn around when possible"
		next = 0
	if game.ticks>=next_eta:
		eta_seconds = Estimate.estimate(route,index,point,game.traffic)
		next_eta = game.ticks+60
	guidance.navigate(instruction,distance(next) if next>0 else "",distance(remaining),Estimate.arrival(eta_seconds))

func _process(_delta:float):
	launch.disabled = get_tree().paused
	if worker and not worker.is_alive():
		var result:Dictionary = worker.wait_to_finish()
		job = null
		worker = null
		finish_plan(result)
		if queued_pin:
			var next := queued_pin
			queued_pin = {}
			plan(next)
	if preparing or download: advance()
	if panel.visible:
		var pixel := preview.get_local_mouse_position()
		if Rect2(Vector2.ZERO,preview.size).has_point(pixel):
			var point := preview.to_map(pixel)
			var place := Geo.unproject(game.district.data.origin,point)
			cursor_label.text = "%.5f, %.5f"%[place.lat,place.lon] if Geo.valid(place) else ""
		else: cursor_label.text = ""
	if get_tree().paused or not route or worker or game.ticks<next_fix: return
	next_fix = game.ticks+8
	update(position2())

# Use the street map's existing geometry. Each segment can occupy several
# buckets, so take it only from the bucket containing its lower corner.
func loaded_roads() -> PackedVector2Array:
	var roads := PackedVector2Array()
	var map = game.street_map
	for cell in map.grid:
		for segment in map.grid[cell]:
			if map.cell(segment[0].min(segment[1]))!=cell: continue
			roads.append(segment[0])
			roads.append(segment[1])
	return roads

func refresh_map(reset:=true):
	if not panel.visible: return
	var shown := pending if pending else trip_path
	var target := candidate
	if not target and destination and route:
		target = destination
		shown = {"points":game.street_map.route}
	var goal := Geo.project(game.district.data.origin,target) if target else Vector2.INF
	var roads:PackedVector2Array = shown.get("roads",PackedVector2Array())
	preview.set_view(position2(),goal,shown.get("points",PackedVector2Array()),
			roads if roads else local_roads,reset)

func pick_destination(point:Vector2):
	if not panel.visible: return
	if preparing or download or request:
		note.text = "Finish or cancel the current request before choosing another point."
		return
	if not point.is_finite() or not game.driving_bounds().has_point(point):
		picker.clear_result()
		note.text = "Outside this drive’s scenery coverage. Choose another point."
		return
	var latlon := Geo.unproject(game.district.data.origin,point)
	var place := Geo.coordinates("%.7f"%latlon.lat,"%.7f"%latlon.lon)
	if not place: return
	picker.fill(place)
	picker.by_position.button_pressed = true
	picker.address.text = ""
	picker.notice.text = "Map pin   ·   "+place.label
	# A* can still be finishing an earlier click. The edited signal has
	# invalidated its result. Keep only the most recent click until it exits.
	if worker:
		queued_pin = place
		candidate = place
		refresh_map(false)
		note.text = "Finding a driving route…"
	else:
		plan(place)

func _exit_tree():
	if download:
		draft.current.cancel()
		download.wait_to_finish()
	draft.release()
	drive.release()
	if worker: worker.wait_to_finish()
