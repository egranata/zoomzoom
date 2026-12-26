extends Control

var menu
var job
var store
var list := ItemList.new()
var preview := preload("res://places/preview_map.gd").new()
var placeholder:Label
var note:Label
var drive:Button
var remove:Button
var ids := []
var selected := ""
var confirming := false

func setup(host):
	menu = host
	name = "SavedTrips"
	store = preload("res://places/saved_trips.gd").new(preload("res://highway_stream.gd").new(),false)
	position = Vector2(-315,0)
	size = Vector2(1280,720)
	menu.label(self,"Saved trips",Vector2(64,46),34,menu.WHITE)
	menu.label(self,"Choose a trip to review its route and drive offline.",Vector2(64,106),18,menu.MUTED)
	menu.label(self,"YOUR TRIPS",Vector2(64,166),15,menu.MINT)
	menu.label(self,"ROUTE PREVIEW",Vector2(664,166),15,menu.MINT)
	list.position = Vector2(64,201)
	list.size = Vector2(552,326)
	list.fixed_column_width = 518
	list.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var background:StyleBoxFlat = menu.style(Color("102833"))
	background.set_content_margin_all(10)
	list.add_theme_stylebox_override("panel",background)
	list.add_theme_stylebox_override("selected",menu.style(Color("205356")))
	list.add_theme_stylebox_override("selected_focus",menu.style(Color("205356")))
	list.add_theme_font_size_override("font_size",16)
	list.add_theme_constant_override("v_separation",19)
	add_child(list)
	list.item_selected.connect(select)
	var pane := Panel.new()
	pane.position = Vector2(664,201)
	pane.size = Vector2(552,326)
	pane.add_theme_stylebox_override("panel",menu.style(Color("102833")))
	add_child(pane)
	placeholder = menu.label(pane,"",Vector2.ZERO,17,menu.MUTED)
	placeholder.size = pane.size
	placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview.size = pane.size
	preview.selectable = false
	pane.add_child(preview)
	note = menu.label(self,"",Vector2(64,541),17,menu.MINT)
	note.size = Vector2(1152,65)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu.button(self,"Back","Back",Vector2(64,625),Vector2(160,52)).pressed.connect(leave)
	remove = menu.button(self,"Remove","Remove",Vector2(664,625),Vector2(228,52))
	remove.pressed.connect(ask_remove)
	drive = menu.button(self,"Drive","Drive offline",Vector2(916,625),Vector2(300,52))
	drive.add_theme_stylebox_override("normal",menu.style(Color("146959")))
	drive.pressed.connect(start)
	refresh()

func refresh():
	list.clear()
	ids = []
	preview.hide()
	placeholder.text = "Select a trip to see the route."
	placeholder.show()
	selected = ""
	drive.disabled = true
	remove.disabled = true
	remove.text = "Remove"
	confirming = false
	var data:Dictionary = store.state()
	if not data:
		note.text = "Cannot read the offline map index."
		return
	ids = data.saved.keys()
	for id in ids:
		var entry:Dictionary = data.saved[id]
		list.add_item(entry.title.rsplit("   ·   ",true,1)[0])
		list.set_item_tooltip(list.item_count-1,"%s\n%.1f MiB including shared scenery"%[entry.title,store._size(entry.objects)/1048576.])
	note.text = "Scenery is verified when you choose Drive offline."
	if not ids:
		placeholder.text = "No saved trips yet"
		note.text = "In the car, open GPS, preview a route and choose Save trip."

func select(index:int):
	if index<0 or index>=ids.size(): return
	selected = ids[index]
	remove.disabled = false
	drive.disabled = false
	confirming = false
	remove.text = "Remove"
	var route:Dictionary = store.route_preview(selected)
	if route.has("error"):
		preview.hide()
		placeholder.text = "Route unavailable"
		placeholder.show()
		drive.disabled = true
		note.text = route.error
		return
	placeholder.hide()
	preview.show()
	preview.set_view(route.start,route.goal,route.points,route.roads)
	note.text = list.get_item_tooltip(index)

func ask_remove():
	if not is_inside_tree() or menu.planner!=self or not selected: return
	if not confirming:
		confirming = true
		remove.text = "Confirm removal"
		note.text = "Remove this trip? Shared scenery remains available to other trips."
		return
	if store.remove(selected): refresh()
	else: note.text = "Could not remove the saved trip."

func start():
	if not is_inside_tree() or menu.planner!=self or not selected or menu.busy or drive.disabled: return
	var trip:Dictionary = store.reopen(selected)
	if trip.has("error"):
		note.text = trip.error
		return
	menu.saved_trip = trip
	menu.location = trip.origin
	menu.options.online = false
	menu.options.photo = trip.photo
	menu.options.saved_tiles = trip.tiles
	menu.options.saved_photo = trip.photo
	if trip.host==300:
		menu.world = menu.options.duplicate()
		menu.world.merge(trip.anchor)
	menu.launch(trip.host)

func leave():
	menu.back()
