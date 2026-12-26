extends SceneTree

const Geo = preload("res://places/geo.gd")
const Streets = preload("res://places/streets.gd")
var failures := 0
var selected := []
var menu
var picker

func check(ok:bool, why:String):
	if not ok:
		failures += 1
		if failures<20: printerr("FAIL ",why)

func _initialize(): run.call_deferred()

func query(query_text:String):
	selected.clear()
	picker.address.text = query_text
	picker.address.text_changed.emit(query_text)
	picker.go.pressed.emit()
	check(not picker.search, "network request "+query_text)
	return selected + picker.matches

func run():
	if not Geo.offline() or not FileAccess.file_exists(OS.get_environment("XDG_DATA_HOME")+"/review45"):
		quit(2)
		return
	var rows:Array = JSON.parse_string(FileAccess.get_file_as_string("res://places/streets.json"))
	for p in rows:
		var region := 200 if p.lat>47.4 and p.lon < -120 else (100 if p.lat<43 else 0)
		check(Geo.valid(p) and Geo.match_region(p)==region, "wrong region "+p.label)
		var exact := Streets.lookup(p.label)
		check(p in exact or (exact.size()==1 and exact[0].label==p.label and exact[0].has("start")),"unsearchable "+p.label)
	print("Full name lookups ",rows.size()," failures ",failures)
	menu = preload("res://launcher.gd").new()
	root.add_child(menu)
	picker = menu.picker
	picker.chosen.disconnect(menu.start_place)
	picker.chosen.connect(func(place): selected.append(place))
	for p in Geo.places().slice(0,21):
		var result = query(p.label)
		check(result.size()==1 and result[0]==p, "curated mismatch "+p.label)
	check(query("Town Pump").size()>=5 and not selected,"same-label ambiguity lost")
	for street in ["5TH Ave., Seattle  wa", "5th avenue seattle", "  5th AVE, WA "]:
		var result = query(street)
		check(result.size()==1 and result[0].label=="5th Avenue, Seattle, WA",street+" returned "+str(result))
	var pine = query("Pine St")
	check(not selected and pine.size()>=3,"missing cross-state alternatives")
	var labels:Array = pine.map(func(p): return p.label)
	print("Pine alternatives ",labels)
	var i:int = labels.find("Pine Street, Elko, NV")
	if i>=0:
		picker.results.item_selected.emit(i)
		picker.star.pressed.emit()
		check(Geo.prefs().saved.any(func(p): return p.label=="Pine Street, Elko, NV"), "favorite mismatch")
		picker.go.pressed.emit()
		check(selected==[pine[i]], "chosen street mismatch")
		Geo.remember(pine[i],"recent")
		var again = query("Pine Street")
		check(again.size()==pine.size() and not selected, "recent suppressed ambiguity")
		picker.by_position.button_pressed=true
		picker.by_position.pressed.emit()
		picker.latitude.text="bad"
		picker.go.pressed.emit()
		check(not picker.chosen_place and not picker.matches and not selected, "stale street after mode change")
	else: check(false,"Elko alternative missing")
	for bad in ["Pine Street, UT","4601 5th Avenue, Seattle, WA","999th Avenue, Seattle","5th Avenue, Missoula"]:
		check(not query(bad), "false match "+bad+" "+str(selected))
	var exact = query("35th Avenue, Missoula, MT")
	if exact.size()==1:
		Geo.remember(exact[0],"recent")
		var partial = query("5th Avenue, Missoula")
		check(not partial, "recent 35th silently used as 5th "+str(partial))
	for city in ["Seattle","Elko","Missoula","Seattle, WA"]:
		var result = query(city)
		check(result.size()>=2 and result.size()<=12 and not selected,"regional suggestions "+city)
		print("Regional suggestions ",city," ",result.size())
	for generic in ["Ave","Ave., Seattle","Avenue, Seattle, WA","Street, Elko","Blvd","Road, Montana","Way"]:
		check(not query(generic) and picker.notice.text.contains("street name"), "unbounded road type "+generic)
	print("Directional generic results ",query("Ave NE, Seattle").size())
	print("Picker failures ",failures)
	quit(int(failures>0))
