extends Control

signal edited
signal chosen(place:Dictionary)
const Streets = preload("res://places/streets.gd")
const Geo = preload("res://places/geo.gd")
static var last_request := -2000
var ui
var address := LineEdit.new()
var latitude := LineEdit.new()
var longitude := LineEdit.new()
var by_address := CheckBox.new()
var by_position := CheckBox.new()
var online := CheckButton.new()
var go:Button
var notice:Label
var search:HTTPRequest
var results := OptionButton.new()
var matches := []
var source := ""
var chosen_place := {}
var star:Button
var verb:String
var departure:Label

func setup(host,action:String,enabled:bool):
	ui = host
	verb = action
	if verb=="Drive there":
		departure = ui.label(self,"",Vector2(0,410),14,Color("80f1c0"))
	size = Vector2(560,500)
	var group := ButtonGroup.new()
	for box in [by_address,by_position]:
		box.button_group = group
		box.text = "Address or place" if box==by_address else "Coordinates"
		box.name = "ByAddress" if box==by_address else "ByPosition"
		box.position = Vector2(0,0 if box==by_address else 109)
		box.add_theme_font_size_override("font_size",19)
		add_child(box)
		box.pressed.connect(clear_result)
	by_address.button_pressed = true
	edit(address,"Address","Street and city, address or landmark",0,43,537)
	edit(latitude,"Latitude","Latitude",0,151,260)
	edit(longitude,"Longitude","Longitude",277,151,260)
	online.name = "Online"
	online.text = "Allow online lookup and scenery downloads"
	online.position = Vector2(0,216)
	online.button_pressed = enabled and not Geo.offline()
	online.disabled = Geo.offline()
	add_child(online)
	online.toggled.connect(func(_value): clear_result())
	notice = ui.label(self,"",Vector2(0,265),15,Color("acc6d2"))
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.size = Vector2(535,67)
	results.name = "Matches"
	results.fit_to_longest_item = false
	results.position = Vector2(0,265)
	results.size = Vector2(537,47)
	results.clip_text = true
	results.item_selected.connect(select_result)
	add_child(results)
	go = ui.button(self,"Go",action,Vector2(0,346),Vector2(407,58))
	go.add_theme_stylebox_override("normal",ui.style(Color("146959")))
	go.add_theme_font_size_override("font_size",20)
	go.pressed.connect(submit)
	star = ui.button(self,"Favorite","Save place",Vector2(421,346),Vector2(116,58))
	star.pressed.connect(favorite)
	clear_result()

func edit(field:LineEdit,id:String,hint:String,x:int,y:int,w:int):
	field.name = id
	field.position = Vector2(x,y)
	field.size = Vector2(w,48)
	field.placeholder_text = hint
	field.max_length = 170 if field==address else 18
	field.clear_button_enabled = true
	field.add_theme_font_size_override("font_size",18)
	field.focus_entered.connect(func():
		var box := by_address if field==address else by_position
		if not box.button_pressed:
			box.button_pressed = true
			clear_result())
	field.text_changed.connect(func(_s):
		by_address.button_pressed = field==address
		if field!=address: by_position.button_pressed = true
		clear_result()
		if field!=address: describe(Geo.coordinates(latitude.text.strip_edges(),longitude.text.strip_edges())))
	field.text_submitted.connect(func(_s): submit())
	add_child(field)

func describe(p:Dictionary):
	if not departure: return
	departure.text = ""
	if not p: return
	var coverage := "Prepared" if Geo.match_region(p)!=300 else "Cache or online"
	var surface := "paved start" if p.has("start") else "surface at load"
	var opts:Dictionary = ui.options
	var direction := "preset" if p.has("start") else ("reverse if two-way" if opts.reverse_start else "road direction")
	departure.text = "%s · %s · %s · %02d:00 · %s"%[coverage,surface,direction,opts.hour,preload("res://weather.gd").NAMES[opts.weather]]

func clear_result():
	describe({})
	edited.emit()
	if search:
		search.cancel_request()
		search.queue_free()
		search = null
	matches = []
	chosen_place = {}
	results.clear()
	results.hide()
	notice.show()
	notice.text = "Online searches send the submitted address to Photon. Map providers receive the approximate area. Leave off for offline use."
	go.disabled = false
	star.disabled = false
	star.text = "Save place"

func fill(p:Dictionary):
	clear_result()
	by_address.button_pressed = true
	address.text = p.label
	latitude.text = str(p.lat)
	longitude.text = str(p.lon)
	chosen_place = p
	notice.text = "%.6f, %.6f"%[p.lat,p.lon]
	describe(p)
	if departure: notice.text += "   ·   "+preload("res://vehicles.gd").MODELS[ui.options.model].title
	update_star()

func update_star():
	star.text = "Save place"
	for saved in Geo.prefs().saved:
		if saved.lat==chosen_place.lat and saved.lon==chosen_place.lon: star.text = "Unsave"

func favorite():
	if not chosen_place:
		submit(true)
		return
	if Geo.remember(chosen_place,"saved"):
		update_star()
		if ui.has_method("refresh_places"): ui.refresh_places()
	else: notice.text = "Could not save this place."

func select_result(i:int):
	edited.emit()
	if i>=0 and i<matches.size():
		chosen_place = matches[i]
		describe(chosen_place)
		update_star()

func present(list:Array,saving:bool,confirm:=false):
	if not list:
		notice.text = "No match. Check the address or try coordinates."
		return
	if list.size()==1 and not confirm:
		fill(list[0])
		if saving: favorite()
		else: chosen.emit(chosen_place)
		return
	matches = list
	results.clear()
	for p in list:
		results.add_item("%s   (%.5f, %.5f)"%[p.label,p.lat,p.lon])
		results.get_popup().set_item_tooltip(results.item_count-1,"%.6f, %.6f"%[p.lat,p.lon])
	results.show()
	notice.hide()
	select_result(0)
	results.grab_focus()

func submit(saving:=false):
	if search or not is_inside_tree(): return
	if chosen_place:
		if saving: favorite()
		else: chosen.emit(chosen_place)
		return
	if by_position.button_pressed:
		var p := Geo.coordinates(latitude.text.strip_edges(),longitude.text.strip_edges())
		if not p:
			notice.text = "Enter latitude from −84 to 84 and longitude between −180 and 180."
			return
		present([p],saving)
		return
	source = address.text.strip_edges().to_lower()
	if source.length()<3:
		notice.text = "Enter an address or place name."
		return
	var state := Geo.prefs()
	var local := []
	var exact := []
	var seen := {}
	for p in state.saved+state.recent+Geo.places():
		var name_lower:String = p.label.to_lower()
		if not (" "+source) in (" "+name_lower): continue
		var coord := "%.7f/%.7f"%[p.lat,p.lon]
		if seen.has(coord): continue
		seen[coord] = true
		if name_lower==source or name_lower.get_slice(",",0)==source: exact.append(p)
		elif local.size()<12: local.append(p)
	# Preserve named drives and exact addresses. Keep ambiguous street
	# names selectable even after one of the choices becomes a recent.
	if not exact and Streets.too_broad(source):
		notice.text = "Include the street name, for example 5th Ave, Seattle."
		return
	var streets := Streets.lookup(source,exact.is_empty())
	var choices := exact.duplicate()
	var labels := {}
	for p in exact: labels[p.label.to_lower()] = true
	for p in streets:
		if not labels.has(p.label.to_lower()): choices.append(p)
	if choices or local:
		present(choices if choices else local,saving)
		return
	var key := source.sha256_text()
	var cached = state.search.get(key,[])
	if cached is Array:
		cached = cached.filter(func(p):return p is Dictionary and Geo.valid(p))
		if cached:
			present(cached,saving,true)
			return
	if not online.button_pressed or Geo.offline():
		notice.text = "No offline result. Enable online lookup or enter coordinates."
		return
	if Time.get_ticks_msec()-last_request<1100:
		notice.text = "Wait a moment before searching again."
		return
	last_request = Time.get_ticks_msec()
	search = HTTPRequest.new()
	add_child(search)
	search.use_threads = true
	search.timeout = 0
	var request := search
	watch(request)
	search.body_size_limit = 262144
	search.max_redirects = 0
	search.request_completed.connect(completed.bind(search,key,saving))
	var url := OS.get_environment("ZOOMZOOM_PHOTON")
	if url.is_empty(): url = "https://photon.komoot.io/api/"
	notice.text = "Finding matching addresses…"
	go.disabled = true
	star.disabled = true
	if not url.begins_with("https://") or search.request(url+"?q="+source.uri_encode()+"&limit=6",["User-Agent: ZoomZoom/3.8 (+https://github.com/egranata/zoomzoom)"])!=OK:
		clear_result()
		notice.text = "Search unavailable. Try coordinates."

func completed(status:int,code:int,_headers:PackedStringArray,body:PackedByteArray,request:HTTPRequest,key:String,saving:bool):
	if request!=search or not is_inside_tree(): return
	clear_result()
	if status!=HTTPRequest.RESULT_SUCCESS or code!=200:
		notice.text = "Search unavailable. Try a saved place or coordinates."
		return
	var response = JSON.parse_string(body.get_string_from_utf8())
	var found := []
	if response is Dictionary and response.get("features") is Array:
		for feature in response.features:
			if not feature is Dictionary or not feature.get("properties") is Dictionary or not feature.get("geometry") is Dictionary: continue
			var c = feature.geometry.get("coordinates")
			if not c is Array or c.size()!=2: continue
			var parts := []
			var info:Dictionary = feature.properties
			for field in ["name","housenumber","street","city","state","country"]:
				if info.get(field) is String and info[field] not in parts:
					if field=="street" and info.has("housenumber") and parts:
						parts[-1] += " "+info[field]
					else: parts.append(info[field])
			var p := {"lat":c[1],"lon":c[0],"label":", ".join(parts).left(190)}
			if Geo.valid(p) and p not in found: found.append(p)
	if found:
		var state := Geo.prefs()
		if state.search.size()>=100: state.search.erase(state.search.keys()[0])
		state.search[key] = found
		Geo.save(state)
	present(found,saving,true)

func watch(request:HTTPRequest):
	var deadline := Time.get_ticks_msec()+14000
	while request==search and Time.get_ticks_msec()<deadline: await get_tree().process_frame
	if request==search:
		clear_result()
		notice.text = "Search timed out. Try again or enter coordinates."
